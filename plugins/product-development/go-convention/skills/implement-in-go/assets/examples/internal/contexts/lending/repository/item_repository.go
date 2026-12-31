// Package repository は、集約を PostgreSQL に保存し、復元する。
package repository

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/item"
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/repository/marshaller"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
)

// ErrItemChanged は、読んだ後に、別の操作が蔵書の状態を変えたことを表す。
var ErrItemChanged = errors.Define(errors.ErrConflict, "item_changed", "蔵書の状態が先に変わった")

// itemConstraints は、制約の名前から、その制約が守る業務の拒否への対応である。
var itemConstraints = rdb.Constraints{
	"active_loan_item_id_key": item.ErrItemOnLoan,
}

// ItemRepository は、蔵書を PostgreSQL に保存し、復元する。
type ItemRepository struct{ clock clock.Clock }

func NewItemRepository(c clock.Clock) *ItemRepository { return &ItemRepository{clock: c} }

var _ item.Repository = (*ItemRepository)(nil)

func (r *ItemRepository) queries(ctx context.Context) (*sqlcgen.Queries, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return nil, err
	}
	return sqlcgen.New(executor), nil
}

// FindByID は、蔵書を、いまの状態の型で返す。
func (r *ItemRepository) FindByID(ctx context.Context, id itemvo.ItemID) (item.Item, error) {
	q, err := r.queries(ctx)
	if err != nil {
		return nil, err
	}
	row, err := q.FindItem(ctx, rdb.UUIDColumn(id.Value()))
	if err != nil {
		return nil, rdb.Translate(ctx, err, nil)
	}
	return marshaller.FindItemRowToItem(id, row)
}

// ApplyLent は、貸した事実と、貸出中であることを記録する。
func (r *ItemRepository) ApplyLent(ctx context.Context, evt item.Lent) error {
	q, err := r.queries(ctx)
	if err != nil {
		return err
	}
	if err := q.InsertLoan(ctx, marshaller.LentToInsertLoanParams(evt)); err != nil {
		return rdb.Translate(ctx, err, itemConstraints)
	}
	if err := q.InsertActiveLoan(ctx, marshaller.LentToInsertActiveLoanParams(evt)); err != nil {
		return rdb.Translate(ctx, err, itemConstraints)
	}
	return nil
}

// ApplyReturned は、貸出中の行を消し、返した事実を記録する。
func (r *ItemRepository) ApplyReturned(ctx context.Context, evt item.Returned) error {
	q, err := r.queries(ctx)
	if err != nil {
		return err
	}
	deleted, err := q.DeleteActiveLoan(ctx, marshaller.ReturnedToDeleteActiveLoanParams(evt))
	if err != nil {
		return rdb.Translate(ctx, err, itemConstraints)
	}
	if deleted == 0 {
		return ErrItemChanged
	}
	// 返した時刻では何も判断しないので、ここで時計から一度だけ取る。
	if err := q.InsertLoanReturn(ctx, marshaller.ReturnedToInsertLoanReturnParams(evt, r.clock.Now())); err != nil {
		return rdb.Translate(ctx, err, itemConstraints)
	}
	return nil
}
