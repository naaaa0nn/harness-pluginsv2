// Package repository は、集約に起きたことを PostgreSQL に保存し、そこから復元する。
package repository

import (
	"context"
	"log/slog"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/repository/marshaller"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/rdb"
	sharedvo "example.com/library/internal/shared/vo"
)

// itemConstraints は、制約の名前から、その制約が守る業務の拒否への対応である。
var itemConstraints = rdb.Constraints{
	"loan_pkey":        item.ErrItemOnLoan,
	"loan_return_pkey": item.ErrItemChanged,
}

// ItemRepository は、蔵書に起きたことを PostgreSQL に保存し、蔵書を復元する。
type ItemRepository struct{ logger *slog.Logger }

func NewItemRepository(logger *slog.Logger) *ItemRepository { return &ItemRepository{logger: logger} }

var _ item.Repository = (*ItemRepository)(nil)

func (r *ItemRepository) queries(ctx context.Context) (*sqlcgen.Queries, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return nil, err
	}
	return sqlcgen.New(executor), nil
}

// FindByID は、蔵書を復元する。記録におかしい所があれば、操作は続けたまま、人が確かめられるように記録する。
func (r *ItemRepository) FindByID(ctx context.Context, id sharedvo.ItemID) (item.Item, error) {
	q, err := r.queries(ctx)
	if err != nil {
		return nil, err
	}
	if _, err := q.FindItem(ctx, rdb.UUIDColumn(id.Value())); err != nil {
		return nil, rdb.Translate(ctx, err, nil)
	}
	rows, err := q.ListItemHistory(ctx, rdb.UUIDColumn(id.Value()))
	if err != nil {
		return nil, rdb.Translate(ctx, err, nil)
	}
	history, err := marshaller.RowsToHistory(rows)
	if err != nil {
		return nil, err
	}
	restored, inconsistencies := item.Restore(id, history)
	for _, found := range inconsistencies {
		r.logger.LogAttrs(ctx, slog.LevelError, "蔵書の貸出の記録に、おかしい所がある",
			slog.String("item_id", id.Value().String()), slog.Int("loan_no", found.Number().Value()), slog.String("problem", found.Problem().Value()))
	}
	return restored, nil
}

// ApplyLent は、貸したことを記録する。同じ番号の貸出が先に入っていれば、制約が断る。
func (r *ItemRepository) ApplyLent(ctx context.Context, evt event.Lent) error {
	q, err := r.queries(ctx)
	if err != nil {
		return err
	}
	if err := q.InsertLoan(ctx, marshaller.LentToInsertLoanParams(evt)); err != nil {
		return rdb.Translate(ctx, err, itemConstraints)
	}
	return nil
}

// ApplyReturned は、返したことと、遅れた時に決まった罰則を記録する。
func (r *ItemRepository) ApplyReturned(ctx context.Context, evt event.Returned) error {
	q, err := r.queries(ctx)
	if err != nil {
		return err
	}
	if err := q.InsertLoanReturn(ctx, marshaller.ReturnedToInsertLoanReturnParams(evt)); err != nil {
		return rdb.Translate(ctx, err, itemConstraints)
	}
	penalty, late := evt.Penalty()
	if !late {
		return nil
	}
	if err := q.InsertLoanPenalty(ctx, marshaller.PenaltyToInsertLoanPenaltyParams(evt, penalty)); err != nil {
		return rdb.Translate(ctx, err, itemConstraints)
	}
	return nil
}
