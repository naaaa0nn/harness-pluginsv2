package vo_test

import (
	"testing"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/item/vo"
)

func TestParseItemID(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		text, want            string
		wantErr               error
	}{
		{
			id: "20c7e7", name: "UUID の文字列から作れる",
			description: `Given: UUID の形の文字列
When: 蔵書の ID にする
Then: 同じ文字列の ID になる`,
			text: "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03", want: "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03",
		},
		{
			id: "20c7e8", name: "UUID でない文字列からは作れない",
			description: `Given: UUID の形でない文字列
When: 蔵書の ID にする
Then: 形式の誤りとして断る`,
			text: "item-a", want: vo.ItemID{}.String(), wantErr: vo.ErrMalformedItemID,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, err := vo.ParseItemID(tt.text)
			require.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, tt.want, got.String())
		})
	}
}

func TestIDIsZero(t *testing.T) {
	t.Parallel()
	given := uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03")
	tests := []struct {
		id, name, description string
		value                 interface{ IsZero() bool }
		want                  bool
	}{
		{
			id: "20c7e9", name: "作っていない蔵書の ID は、無いと分かる",
			description: `Given: ゼロ値の蔵書の ID
When: ID があるかを見る
Then: 無い`,
			value: vo.ItemID{}, want: true,
		},
		{
			id: "20c7ea", name: "作った蔵書の ID は、あると分かる",
			description: `Given: UUID から作った蔵書の ID
When: ID があるかを見る
Then: ある`,
			value: vo.NewItemIDFromUUID(given),
		},
		{
			id: "20c7eb", name: "作っていない貸出の ID は、無いと分かる",
			description: `Given: ゼロ値の貸出の ID
When: ID があるかを見る
Then: 無い`,
			value: vo.LoanID{}, want: true,
		},
		{
			id: "20c7ec", name: "作った貸出の ID は、あると分かる",
			description: `Given: UUID から作った貸出の ID
When: ID があるかを見る
Then: ある`,
			value: vo.NewLoanIDFromUUID(given),
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, tt.want, tt.value.IsZero())
		})
	}
}
