package vo_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/member/vo"
)

func TestNewLentCount(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		n                     int
		wantErr               error
	}{
		{
			id: "e83b01", name: "0冊を受け入れる",
			description: `Given: 一冊も借りていない
When: 冊数を作る
Then: 0冊になる`,
		},
		{
			id: "e83b02", name: "負の冊数を断る",
			description: `Given: 数えた結果が -1 である
When: 冊数を作る
Then: 負の冊数として断る`,
			n: -1, wantErr: vo.ErrNegativeLentCount,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := vo.NewLentCount(tt.n)
			require.ErrorIs(t, err, tt.wantErr)
			assert.Zero(t, got.Value())
		})
	}
}

func TestLentCountNext(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		lent, want            int
	}{
		{
			id: "a81f43", name: "一冊借りると、冊数が一つ増える",
			description: `Given: 借りている冊数は9
When: もう一冊借りる
Then: 借りている冊数は10`,
			lent: 9, want: 10,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			lent, err := vo.NewLentCount(tt.lent)
			require.NoError(t, err)
			assert.Equal(t, tt.want, lent.Next().Value())
		})
	}
}
