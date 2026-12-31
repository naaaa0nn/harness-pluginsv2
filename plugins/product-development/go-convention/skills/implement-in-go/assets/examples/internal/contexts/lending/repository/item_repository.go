// Package repository は、集約を PostgreSQL から読み、集約に起きたことを保存する。
package repository

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository/marshaller"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/rdb"
	sharedvo "example.com/library/internal/shared/vo"
)

// itemConstraints は、制約の名前から、その制約が守る業務の拒否への対応である。
var itemConstraints = rdb.Constraints{"loan_item_id_on_loan_key": item.ErrItemOnLoan}

// ItemRepository は、蔵書を PostgreSQL に保存する。貸出と貸出停止の ID は、業務の判断が使わないので、保存する時に付ける。
type ItemRepository struct{ ids idgen.Generator }

func NewItemRepository(ids idgen.Generator) *ItemRepository { return &ItemRepository{ids: ids} }

var _ item.Repository = (*ItemRepository)(nil)

func (r *ItemRepository) FindByID(ctx context.Context, id sharedvo.ItemID) (item.Item, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return nil, err
	}
	row, err := sqlcgen.New(executor).FindItem(ctx, rdb.UUIDColumn(id.Value()))
	if err != nil {
		return nil, rdb.Translate(ctx, err, nil)
	}
	return marshaller.RowToItem(row)
}

// ApplyLent は、貸出を始め、貸したことを記録する。貸出中の貸出が先に入っていれば、一意索引が断る。
func (r *ItemRepository) ApplyLent(ctx context.Context, evt event.ItemLentEvent) error {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return err
	}
	q := sqlcgen.New(executor)
	loan := vo.NewLoanIDFromUUID(r.ids.NewID())
	if err := q.InsertLoan(ctx, marshaller.EventToInsertLoanParams(loan, evt)); err != nil {
		return rdb.Translate(ctx, err, itemConstraints)
	}
	if err := q.InsertItemLent(ctx, marshaller.EventToInsertItemLentParams(loan, evt)); err != nil {
		return rdb.Translate(ctx, err, nil)
	}
	return nil
}

// ApplyReturned は、貸出を終え、返されたことと、遅れた時の貸出停止を記録する。
func (r *ItemRepository) ApplyReturned(ctx context.Context, evt event.ItemReturnedEvent) error {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return err
	}
	q := sqlcgen.New(executor)
	ended, err := q.MarkLoanReturned(ctx, rdb.UUIDColumn(evt.Loan().Value()))
	if err != nil {
		return rdb.Translate(ctx, err, nil)
	}
	if ended == 0 { // 読んだ後に、別の返却が終わらせている
		return item.ErrItemChanged
	}
	if err := q.InsertItemReturned(ctx, marshaller.EventToInsertItemReturnedParams(evt)); err != nil {
		return rdb.Translate(ctx, err, nil)
	}
	suspended, late := evt.MemberSuspended()
	if !late {
		return nil
	}
	suspension := rdb.UUIDColumn(r.ids.NewID())
	if err := q.InsertMemberSuspended(ctx, sqlcgen.InsertMemberSuspendedParams{
		SuspensionID: suspension, MemberID: rdb.UUIDColumn(suspended.Member().Value()), SuspendedAt: suspended.SuspendedAt().Value(), SuspendedUntil: suspended.SuspendedUntil().Value(),
	}); err != nil {
		return rdb.Translate(ctx, err, nil)
	}
	if err := q.InsertLateReturnSuspension(ctx, sqlcgen.InsertLateReturnSuspensionParams{LoanID: rdb.UUIDColumn(evt.Loan().Value()), SuspensionID: suspension}); err != nil {
		return rdb.Translate(ctx, err, nil)
	}
	return nil
}
