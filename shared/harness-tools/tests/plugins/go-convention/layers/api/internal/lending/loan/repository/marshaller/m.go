package marshaller

import (
	"example.com/library/api/internal/lending/loan/domain"
	"example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/repository/sqlcgen"
)

func ReturnedToRow(evt domain.Returned) sqlcgen.Row { return sqlcgen.Row{ID: evt.ID.Value()} }

func RowToLoan(row sqlcgen.Row) (domain.Loan, error) {
	id, err := vo.NewLoanID(row.ID)
	if err != nil {
		return nil, err
	}
	return domain.RestoreOnLoan(id), nil
}
