package vo_test

import (
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"pgregory.net/rapid"

	"example.com/library/internal/contexts/lending/domain/item/vo"
)

func TestLentAtDue(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		lentAt                time.Time
		want                  string
	}{
		{
			id: "20c7e1", name: "日本時間で日付が変わった直後は、新しい日から数える",
			description: `Given: 協定世界時の9月30日 15:00（日本時間の10月1日 0:00）に借りた
When: 返却期限を求める
Then: 10月15日である`,
			lentAt: time.Date(2026, 9, 30, 15, 0, 0, 0, time.UTC), want: "2026-10-15",
		},
		{
			id: "20c7e4", name: "日本時間で日付が変わる直前は、前の日から数える",
			description: `Given: 協定世界時の9月30日 14:59:59（日本時間の9月30日 23:59:59）に借りた
When: 返却期限を求める
Then: 10月14日である`,
			lentAt: time.Date(2026, 9, 30, 14, 59, 59, 0, time.UTC), want: "2026-10-14",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, tt.want, vo.NewLentAt(tt.lentAt).Due().Value().Format(time.DateOnly))
		})
	}

	t.Run("20c7e5 INV-01 返却期限は、日本の暦で14日後の日付である", func(t *testing.T) {
		t.Parallel()
		// 根拠: 決まり4「返却期限は、貸した日の14日後である。日付は日本時間で数える」。
		tokyo, err := time.LoadLocation("Asia/Tokyo") // 実装が使う固定の時差と別に、暦の情報から求める
		require.NoError(t, err)
		rapid.Check(t, func(t *rapid.T) {
			second := rapid.Int64Range(time.Date(2000, 1, 1, 0, 0, 0, 0, time.UTC).Unix(), time.Date(2100, 1, 1, 0, 0, 0, 0, time.UTC).Unix()).Draw(t, "second")
			lentAt := time.Unix(second, 0)
			require.Equal(t, lentAt.In(tokyo).AddDate(0, 0, 14).Format(time.DateOnly), vo.NewLentAt(lentAt).Due().Value().Format(time.DateOnly))
		})
	})
}
