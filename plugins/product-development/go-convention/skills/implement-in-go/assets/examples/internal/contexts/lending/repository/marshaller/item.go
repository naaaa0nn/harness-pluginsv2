// Package marshaller は、DB の行と、集約とイベントを変換する。
package marshaller

import (
	"uuid"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	sharedvo "example.com/library/internal/shared/vo"
)

// RowToItem は、貸出中の貸出があるかで、空きか貸出中かを決める。期限は保存した値を使い、計算し直さない。
func RowToItem(row sqlcgen.FindItemRow) (item.Item, error) {
	id := sharedvo.NewItemIDFromUUID(row.ItemID.Bytes)
	if !row.LoanID.Valid {
		return item.NewAvailable(id), nil
	}
	if !row.DueOn.Valid { // 貸した記録の無い貸出
		return nil, errors.With(errors.Stored(nil, "restore_item"), "loan_id", row.LoanID.String())
	}
	return item.NewOnLoan(id, vo.NewLoanIDFromUUID(row.LoanID.Bytes), sharedvo.NewMemberIDFromUUID(row.MemberID.Bytes), vo.NewDue(row.DueOn.Time)), nil
}

func EventToInsertLoanParams(loan vo.LoanID, evt event.ItemLentEvent) sqlcgen.InsertLoanParams {
	return sqlcgen.InsertLoanParams{LoanID: rdb.UUIDColumn(loan.Value()), ItemID: rdb.UUIDColumn(evt.Item().Value()), MemberID: rdb.UUIDColumn(evt.Member().Value())}
}

func EventToInsertItemLentParams(loan vo.LoanID, evt event.ItemLentEvent) sqlcgen.InsertItemLentParams {
	return sqlcgen.InsertItemLentParams{LoanID: rdb.UUIDColumn(loan.Value()), LentAt: evt.LentAt().Value(), DueOn: evt.Due().Value()}
}

func EventToInsertItemReturnedParams(evt event.ItemReturnedEvent) sqlcgen.InsertItemReturnedParams {
	return sqlcgen.InsertItemReturnedParams{LoanID: rdb.UUIDColumn(evt.Loan().Value()), ReturnedAt: evt.ReturnedAt().Value()}
}

func EventToInsertMemberSuspendedParams(suspension uuid.UUID, evt event.MemberSuspendedEvent) sqlcgen.InsertMemberSuspendedParams {
	return sqlcgen.InsertMemberSuspendedParams{SuspensionID: rdb.UUIDColumn(suspension), MemberID: rdb.UUIDColumn(evt.Member().Value()), SuspendedAt: evt.SuspendedAt().Value(), SuspendedUntil: evt.SuspendedUntil().Value()}
}

func EventToInsertLateReturnSuspensionParams(suspension uuid.UUID, evt event.ItemReturnedEvent) sqlcgen.InsertLateReturnSuspensionParams {
	return sqlcgen.InsertLateReturnSuspensionParams{LoanID: rdb.UUIDColumn(evt.Loan().Value()), SuspensionID: rdb.UUIDColumn(suspension)}
}
