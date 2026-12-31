// Package query は、クエリサービスを PostgreSQL で実装する。
package query

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/query/sqlcgen"
	readusecase "example.com/library/internal/contexts/lending/usecase/query"
	"example.com/library/internal/crosscutting/rdb"
	sharedvo "example.com/library/internal/shared/vo"
)

// ItemQueryService は、蔵書を PostgreSQL から読む。
type ItemQueryService struct{}

func NewItemQueryService() *ItemQueryService { return &ItemQueryService{} }

var _ readusecase.ItemQueryService = (*ItemQueryService)(nil)

func (s *ItemQueryService) ListBorrowedItems(ctx context.Context, member sharedvo.MemberID) ([]readusecase.BorrowedItem, error) {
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
		items = append(items, readusecase.BorrowedItem{Item: sharedvo.NewItemIDFromUUID(row.ItemID.Bytes), Title: row.Title, Due: vo.NewDue(row.DueOn)})
	}
	return items, nil
}

func (s *ItemQueryService) FindCurrentLoan(ctx context.Context, item sharedvo.ItemID) (readusecase.CurrentLoan, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return readusecase.CurrentLoan{}, err
	}
	row, err := sqlcgen.New(executor).FindCurrentLoan(ctx, rdb.UUIDColumn(item.Value()))
	if err != nil {
		return readusecase.CurrentLoan{}, rdb.Translate(ctx, err, nil)
	}
	return readusecase.CurrentLoan{Item: item, Title: row.Title, Loan: vo.NewLoanIDFromUUID(row.LoanID.Bytes)}, nil
}
