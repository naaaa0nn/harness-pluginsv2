package marshaller

import (
	"example.com/library/internal/contexts/lending/domain/loan"
	"example.com/library/internal/contexts/lending/domain/loan/vo"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
)

func ReturnedToRow(evt loan.Returned) sqlcgen.Row { return sqlcgen.Row{ID: evt.ID.Value()} }

func RowToLoan(row sqlcgen.Row) (loan.Loan, error) {
	id, err := vo.NewLoanID(row.ID)
	if err != nil {
		return nil, err
	}
	return loan.RestoreOnLoan(id), nil
}
