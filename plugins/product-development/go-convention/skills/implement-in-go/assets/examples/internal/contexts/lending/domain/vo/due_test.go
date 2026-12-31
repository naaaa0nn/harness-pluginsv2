package vo_test

import (
	"testing"
	"time"

	"github.com/stretchr/testify/assert"

	"example.com/library/internal/contexts/lending/domain/vo"
)

func TestDateValuesKeepOnlyDate(t *testing.T) {
	t.Parallel()
	tokyo := time.FixedZone("JST", 9*60*60)
	want := time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC)
	tests := []struct {
		id, name, description string
		in                    time.Time
	}{
		{
			id: "71d0b1", name: "時刻が付いていても、日付だけを残す",
			description: `Given: 10月15日の12時34分
When: 返却期限と、貸出停止の最後の日を作る
Then: どちらも10月15日である`,
			in: time.Date(2026, 10, 15, 12, 34, 0, 0, time.UTC),
		},
		{
			id: "71d0b2", name: "日本時間の0時でも、前の日にならない",
			description: `Given: 日本時間の10月15日の0時（協定世界時の10月14日 15:00）
When: 返却期限と、貸出停止の最後の日を作る
Then: どちらも10月15日である`,
			in: time.Date(2026, 10, 15, 0, 0, 0, 0, tokyo),
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, want, vo.NewDue(tt.in).Value())
			assert.Equal(t, want, vo.NewSuspendedUntil(tt.in).Value())
		})
	}
}
