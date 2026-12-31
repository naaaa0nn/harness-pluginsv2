package vo_test

import (
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/vo"
)

func TestParseLoanID(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		text, want            string
		wantErr               error
	}{
		{
			id: "20c7f1", name: "UUID の文字列から作れる",
			description: `Given: UUID の形の文字列
When: 貸出の ID にする
Then: 同じ文字列の ID になる`,
			text: "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03", want: "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03",
		},
		{
			id: "20c7f2", name: "UUID でない文字列からは作れない",
			description: `Given: UUID の形でない文字列
When: 貸出の ID にする
Then: 形式の誤りとして断る`,
			text: "loan-a", want: vo.LoanID{}.Value().String(), wantErr: vo.ErrMalformedLoanID,
		},
		{
			id: "20c7f3", name: "全部がゼロの UUID からは作れない",
			description: `Given: 値を入れ忘れた、全部がゼロの UUID
When: 貸出の ID にする
Then: 形式の誤りとして断る`,
			text: "00000000-0000-0000-0000-000000000000", want: vo.LoanID{}.Value().String(), wantErr: vo.ErrMalformedLoanID,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := vo.ParseLoanID(tt.text)
			require.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, tt.want, got.Value().String())
		})
	}
}
