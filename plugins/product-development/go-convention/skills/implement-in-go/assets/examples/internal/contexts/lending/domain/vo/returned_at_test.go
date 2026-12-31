package vo_test

import (
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"pgregory.net/rapid"

	"example.com/library/internal/contexts/lending/domain/vo"
)

func TestReturnedAtSuspendedUntil(t *testing.T) {
	t.Parallel()
	due := vo.NewDue(time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC))
	tests := []struct {
		id, name, description string
		returnedAt            time.Time
		want                  string // 貸出停止の最後の日。空なら停止しない
	}{
		{
			id: "71d0a1", name: "日本時間で期限の日が終わる直前は、遅れていない",
			description: `Given: 返却期限は10月15日である
When: 協定世界時の10月15日 14:59:59（日本時間の10月15日 23:59:59）に返す
Then: 貸出停止にならない`,
			returnedAt: time.Date(2026, 10, 15, 14, 59, 59, 0, time.UTC),
		},
		{
			id: "71d0a2", name: "日本時間で期限の日が終わった直後は、遅れている",
			description: `Given: 返却期限は10月15日である
When: 協定世界時の10月15日 15:00（日本時間の10月16日 0:00）に返す
Then: 貸出停止の最後の日は10月23日である`,
			returnedAt: time.Date(2026, 10, 15, 15, 0, 0, 0, time.UTC), want: "2026-10-23",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, late := vo.NewReturnedAt(tt.returnedAt).SuspendedUntil(due)
			require.Equal(t, tt.want != "", late)
			if !late {
				assert.Zero(t, got)
				return
			}
			assert.Equal(t, tt.want, got.Value().Format(time.DateOnly))
		})
	}

	t.Run("71d0a3 INV-01 貸出停止は、返した日から数えて8日間である", func(t *testing.T) {
		t.Parallel()
		// 根拠: 決まり9「返した日から、その7日後の日まで借りられない」。
		tokyo, err := time.LoadLocation("Asia/Tokyo") // 実装が使う固定の時差と別に、暦の情報から求める
		require.NoError(t, err)
		rapid.Check(t, func(t *rapid.T) {
			second := rapid.Int64Range(due.Value().AddDate(0, 0, 1).Unix(), time.Date(2100, 1, 1, 0, 0, 0, 0, time.UTC).Unix()).Draw(t, "second")
			at := time.Unix(second, 0).In(tokyo)
			until, late := vo.NewReturnedAt(at).SuspendedUntil(due)
			require.True(t, late)
			midnight := time.Date(at.Year(), at.Month(), at.Day(), 0, 0, 0, 0, tokyo)
			require.True(t, until.Covers(vo.NewLentAt(at)))
			require.True(t, until.Covers(vo.NewLentAt(midnight.AddDate(0, 0, 8).Add(-time.Second))))
			require.False(t, until.Covers(vo.NewLentAt(midnight.AddDate(0, 0, 8))))
		})
	})
}
