// Package query は、蔵書の一覧を PostgreSQL から読む。
package query

import (
	"context"

	itemvo "example.com/library/api/internal/lending/item/domain/vo"
	"example.com/library/api/internal/lending/item/query/sqlcgen"
	readusecase "example.com/library/api/internal/lending/item/usecase/query"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/shared/vo"
)

// ItemQueryService は、蔵書の一覧を PostgreSQL から読む。
type ItemQueryService struct{}

func NewItemQueryService() *ItemQueryService { return &ItemQueryService{} }

var _ readusecase.ItemQueryService = (*ItemQueryService)(nil)

func (s *ItemQueryService) ListBorrowedItems(ctx context.Context, member vo.MemberID) ([]readusecase.BorrowedItem, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return nil, err
	}
	rows, err := sqlcgen.New(executor).ListBorrowedItems(ctx, rdb.UUIDColumn(member.Value()))
	if err != nil {
		return nil, rdb.Translate(ctx, err, nil)
	}
	items := make([]readusecase.BorrowedItem, 0, len(rows))
	for _, row := range rows {
		item, err := listBorrowedItemsRowToBorrowedItem(row)
		if err != nil {
			return nil, err
		}
		items = append(items, item)
	}
	return items, nil
}

func listBorrowedItemsRowToBorrowedItem(row sqlcgen.ListBorrowedItemsRow) (readusecase.BorrowedItem, error) {
	if !row.ItemID.Valid {
		return readusecase.BorrowedItem{}, errors.Stored(nil, "restore_borrowed_item")
	}
	return readusecase.BorrowedItem{Item: itemvo.NewItemIDFromUUID(row.ItemID.Bytes), Due: itemvo.NewDue(row.DueOn)}, nil
}
