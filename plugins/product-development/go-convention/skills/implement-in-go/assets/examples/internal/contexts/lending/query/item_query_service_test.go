package query_test

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/query"
	"example.com/library/internal/contexts/lending/repository/builders"
	readusecase "example.com/library/internal/contexts/lending/usecase/query"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

func TestItemQueryServiceListBorrowedItems(t *testing.T) {
	memberA := vo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	memberB := vo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f12"))
	const (
		item1 = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f21"
		item2 = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f22"
		item3 = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f23"
	)
	lent := func(id string, day int) builders.LentItemBuilder { // 期限は、借りた日の14日後になる
		return builders.NewLentItemBuilder(memberA).WithItem(itemvo.NewItemIDFromUUID(uuid.MustParse(id))).WithLentAt(time.Date(2026, 10, day, 1, 0, 0, 0, time.UTC))
	}
	type row struct{ item, due string }

	tests := []struct {
		id, name, description string
		lent                  []builders.LentItemBuilder // Given: 書く順に並べる
		want                  []row
	}{
		{
			id: "5d1c70", name: "返却期限の近い順に返す",
			description: `Given: 利用者Aが、期限が10月17日の蔵書2冊と、10月16日の1冊を、期限の遅い順に借りている
When: 利用者Aが借りている蔵書を見る
Then: 期限の近い順に3冊が並び、同じ期限なら蔵書の ID の順になる`,
			lent: []builders.LentItemBuilder{lent(item3, 3), lent(item2, 3), lent(item1, 2)},
			want: []row{{item1, "2026-10-16"}, {item2, "2026-10-17"}, {item3, "2026-10-17"}},
		},
		{
			id: "e27a94", name: "何も借りていなければ、空の一覧を返す",
			description: `Given: 利用者Aは借りていない
When: 利用者Aが借りている蔵書を見る
Then: 一覧は空である`,
			want: []row{},
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t)
			ctx := t.Context()
			// 返してはいけない行
			builders.NewLentItemBuilder(memberB).Build(ctx, t)
			builders.NewLentItemBuilder(memberA).BuildReturned(ctx, t)
			for _, item := range tt.lent {
				item.Build(ctx, t)
			}
			reader := tx.NewPostgresReadManager(suite.Database.Client(), slog.New(slog.DiscardHandler))

			items, err := reader.Read(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) ([]readusecase.BorrowedItem, error) {
				return query.NewItemQueryService().ListBorrowedItems(ctx, memberA)
			})

			require.NoError(t, err)
			got := make([]row, 0, len(items))
			for _, item := range items {
				got = append(got, row{item.Item.String(), item.Due.String()})
			}
			assert.Equal(t, tt.want, got)
		})
	}
}

func TestItemQueryServiceRequiresTransaction(t *testing.T) {
	memberA := vo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	tests := []struct {
		id, name, description string
		wantErr               error
	}{
		{
			id: "e27a95", name: "トランザクションの外では読まない",
			description: `Given: トランザクションを始めていない
When: 利用者Aが借りている蔵書を読む
Then: 呼び方の誤りとして失敗する`,
			wantErr: rdb.ErrNoTransaction,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			_, err := query.NewItemQueryService().ListBorrowedItems(t.Context(), memberA)
			require.ErrorIs(t, err, tt.wantErr)
		})
	}
}
