package repository

import (
	"context"
	"example.com/library/api/internal/lending/loan/domain"
	"example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/repository/sqlcgen"
	"example.com/library/internal/crosscutting/rdb"
)

type LoanRepository struct{}

func (LoanRepository) FindLoan(_ context.Context, id vo.LoanID) (domain.Loan, error) {
	row := sqlcgen.Row{ID: id.Value()}
	id, err := vo.NewLoanID(row.ID)
	if err != nil {
		return nil, rdb.Translate(err)
	}
	return domain.RestoreOnLoan(id), nil
}
