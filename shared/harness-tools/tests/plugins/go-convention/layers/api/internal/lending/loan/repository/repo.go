package repository

import (
	"context"
	"example.com/library/api/internal/lending/loan/domain"
	"example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/repository/marshaller"
	"example.com/library/api/internal/lending/loan/repository/sqlcgen"
	"example.com/library/internal/crosscutting/rdb"
)

type LoanRepository struct{}

func (LoanRepository) FindByID(_ context.Context, id vo.LoanID) (domain.Loan, error) {
	loan, err := marshaller.RowToLoan(sqlcgen.Row{ID: id.Value()})
	if err != nil {
		return nil, rdb.Translate(err)
	}
	return loan, nil
}
