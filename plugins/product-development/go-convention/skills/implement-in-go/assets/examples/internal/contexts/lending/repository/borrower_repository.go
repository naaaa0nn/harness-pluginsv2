package repository

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/repository/marshaller"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/rdb"
	sharedvo "example.com/library/internal/shared/vo"
)

// BorrowerRepository は、借り手を PostgreSQL から復元する。
type BorrowerRepository struct{}

func NewBorrowerRepository() *BorrowerRepository { return &BorrowerRepository{} }

var _ borrower.Repository = (*BorrowerRepository)(nil)

// FindByID は、利用者の行をロックしてから、借り手の履歴を読む。借りられるかは判断しない。
func (r *BorrowerRepository) FindByID(ctx context.Context, id sharedvo.MemberID) (borrower.Borrower, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return borrower.Borrower{}, err
	}
	q := sqlcgen.New(executor)
	// ロックと履歴を一つの SQL 文にすると、待った後も、待つ前の履歴が返る。
	if _, err := q.LockMember(ctx, rdb.UUIDColumn(id.Value())); err != nil {
		return borrower.Borrower{}, rdb.Translate(ctx, err, nil)
	}
	found, err := q.ListBorrowerHistory(ctx, rdb.UUIDColumn(id.Value()))
	if err != nil {
		return borrower.Borrower{}, rdb.Translate(ctx, err, nil)
	}
	rows := make([]sqlcgen.ListItemHistoryRow, 0, len(found))
	for _, row := range found {
		rows = append(rows, sqlcgen.ListItemHistoryRow(row))
	}
	history, err := marshaller.RowsToHistory(rows)
	if err != nil {
		return borrower.Borrower{}, err
	}
	return borrower.Restore(id, history), nil
}
