package marshaller

import (
	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/errors"
	sharedvo "example.com/library/internal/shared/vo"
)

// RowsToBorrower は、貸出中の貸出ごとの行を、期限の一覧と、最も遅い貸出停止にする。
func RowsToBorrower(id sharedvo.MemberID, rows []sqlcgen.ListOnLoanAndSuspensionRow) (borrower.Borrower, error) {
	var dues []vo.Due
	var suspendedUntil *vo.SuspendedUntil
	for _, row := range rows {
		if row.SuspendedUntil.Valid { // どの行にも同じ値が入る
			until := vo.NewSuspendedUntil(row.SuspendedUntil.Time)
			suspendedUntil = &until
		}
		if !row.LoanID.Valid {
			continue
		}
		if !row.DueOn.Valid { // 数えずに進めると、上限を超えて貸す
			return borrower.Borrower{}, errors.With(errors.Stored(nil, "restore_borrower"), "loan_id", row.LoanID.String())
		}
		dues = append(dues, vo.NewDue(row.DueOn.Time))
	}
	return borrower.NewBorrower(id, dues, suspendedUntil), nil
}
