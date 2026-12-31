package marshaller

import (
	"time"

	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	sharedvo "example.com/library/internal/shared/vo"
)

// FindItemRowToItem は、貸出中の行があるかで状態の型を選ぶ。返したのに貸出中の行が残るのは、書き忘れか破損である。
func FindItemRowToItem(id sharedvo.ItemID, row sqlcgen.FindItemRow) (item.Item, error) {
	if row.IsReturned {
		return nil, errors.With(errors.Stored(nil, "restore_item"), "item_id", id.Value().String())
	}
	if !row.LoanID.Valid {
		item, err := item.RestoreAvailable(id)
		if err != nil {
			return nil, errors.With(errors.Stored(err, "restore_item"), "item_id", id.Value().String())
		}
		return item, nil
	}
	item, err := item.RestoreOnLoan(id, sharedvo.NewLoanIDFromUUID(row.LoanID.Bytes))
	if err != nil {
		return nil, errors.With(errors.Stored(err, "restore_item"), "item_id", id.Value().String())
	}
	return item, nil
}

func LentToInsertLoanParams(evt item.Lent) sqlcgen.InsertLoanParams {
	return sqlcgen.InsertLoanParams{
		LoanID:   rdb.UUIDColumn(evt.Loan().Value()),
		ItemID:   rdb.UUIDColumn(evt.Item().Value()),
		MemberID: rdb.UUIDColumn(evt.Member().Value()),
		LentAt:   evt.LentAt().Value(),
		DueOn:    evt.Due().Value(),
	}
}

func LentToInsertActiveLoanParams(evt item.Lent) sqlcgen.InsertActiveLoanParams {
	return sqlcgen.InsertActiveLoanParams{
		ItemID:   rdb.UUIDColumn(evt.Item().Value()),
		LoanID:   rdb.UUIDColumn(evt.Loan().Value()),
		MemberID: rdb.UUIDColumn(evt.Member().Value()),
	}
}

func ReturnedToDeleteActiveLoanParams(evt item.Returned) sqlcgen.DeleteActiveLoanParams {
	return sqlcgen.DeleteActiveLoanParams{ItemID: rdb.UUIDColumn(evt.Item().Value()), LoanID: rdb.UUIDColumn(evt.Loan().Value())}
}

func ReturnedToInsertLoanReturnParams(evt item.Returned, returnedAt time.Time) sqlcgen.InsertLoanReturnParams {
	return sqlcgen.InsertLoanReturnParams{LoanID: rdb.UUIDColumn(evt.Loan().Value()), ReturnedAt: returnedAt}
}
