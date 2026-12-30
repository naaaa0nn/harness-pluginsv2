package command

import (
	"context"
	"example.com/library/api/internal/lending/loan/domain"
	"example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/tx"
)

type ReturnBook struct {
	txm   tx.Manager
	loans domain.LoanRepository
	ids   idgen.Generator
}

func (u ReturnBook) Execute(ctx context.Context, id vo.LoanID) error {
	return u.txm.Run(ctx, func(ctx context.Context) error {
		loan, err := u.loans.FindLoan(ctx, id)
		if err != nil {
			return err
		}
		result, err := loan.Return()
		if err != nil {
			return err
		}
		return u.loans.ApplyReturned(ctx, result.Event)
	})
}
