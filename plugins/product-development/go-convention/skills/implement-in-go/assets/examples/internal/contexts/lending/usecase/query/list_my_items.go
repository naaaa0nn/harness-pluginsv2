package query

import (
	"context"

	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// readTxOptions は、READ COMMITTED にする。どの usecase も一つの文で読むので、同じ時点の値になる。
var readTxOptions = tx.Options{Isolation: tx.ReadCommitted}

// ListMyItemsUsecase は、利用者が借りている蔵書の一覧を返す。
type ListMyItemsUsecase struct {
	tx    *tx.ReadManager
	items ItemQueryService
}

func NewListMyItemsUsecase(m *tx.ReadManager, items ItemQueryService) *ListMyItemsUsecase {
	return &ListMyItemsUsecase{tx: m, items: items}
}

func (u *ListMyItemsUsecase) Execute(ctx context.Context, member sharedvo.MemberID) ([]BorrowedItem, error) {
	return u.tx.Read(ctx, readTxOptions, func(ctx context.Context) ([]BorrowedItem, error) {
		return u.items.ListBorrowedItems(ctx, member)
	})
}
