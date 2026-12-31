package repository

import (
	"context"
	"example.com/library/internal/contexts/lending/domain/loan"
	"example.com/library/internal/contexts/lending/domain/loan/vo"
	"example.com/library/internal/contexts/lending/repository/marshaller"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/rdb"
)

type LoanRepository struct{}

func (LoanRepository) FindByID(_ context.Context, id vo.LoanID) (loan.Loan, error) {
	loan, err := marshaller.RowToLoan(sqlcgen.Row{ID: id.Value()})
	if err != nil {
		return nil, rdb.Translate(err)
	}
	return loan, nil
}
