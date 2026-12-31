package vo_test

import (
	"testing"
	"uuid"

	"github.com/stretchr/testify/assert"

	"example.com/library/internal/contexts/lending/domain/vo"
)

func TestBorrowPermitIsZero(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		permit                vo.BorrowPermit
		want                  bool
	}{
		{
			id: "a81f41", name: "渡し忘れた許可は、無いと分かる",
			description: `Given: ゼロ値の許可
When: 許可があるかを見る
Then: 無い`,
			want: true,
		},
		{
			id: "a81f42", name: "利用者に出した許可は、あると分かる",
			description: `Given: 利用者Aに出した許可
When: 許可があるかを見る
Then: ある`,
			permit: vo.NewBorrowPermit(vo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))),
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, tt.want, tt.permit.IsZero())
		})
	}
}
