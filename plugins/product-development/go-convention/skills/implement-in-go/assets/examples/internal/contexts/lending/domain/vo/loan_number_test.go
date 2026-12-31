package vo_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/vo"
)

func TestNewLoanNumber(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		n                     int
		wantErr               error
	}{
		{
			id: "3f92b1", name: "0は、貸出の番号にならない",
			description: `Given: 番号は0である
When: 貸出の番号を作る
Then: 断る`,
			n: 0, wantErr: vo.ErrMalformedLoanNumber,
		},
		{
			id: "3f92b2", name: "1は、最初の貸出の番号である",
			description: `Given: 番号は1である
When: 貸出の番号を作る
Then: 最初の番号と等しい`,
			n: 1,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := vo.NewLoanNumber(tt.n)
			require.ErrorIs(t, err, tt.wantErr)
			if tt.wantErr != nil {
				assert.Zero(t, got)
				return
			}
			assert.Equal(t, vo.FirstLoanNumber(), got)
		})
	}
}
