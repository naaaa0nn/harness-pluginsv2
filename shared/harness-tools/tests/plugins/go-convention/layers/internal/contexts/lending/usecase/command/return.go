package command

import (
	"context"
	"example.com/library/internal/contexts/lending/domain/loan"
	"example.com/library/internal/contexts/lending/domain/loan/vo"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/tx"
)

type ReturnBook struct {
	txm   tx.Manager
	loans loan.LoanRepository
	clock clock.Clock
	ids   idgen.Generator
}

func (u ReturnBook) Execute(ctx context.Context, id vo.LoanID) error {
	return u.txm.Run(ctx, func(ctx context.Context) error {
		loan, err := u.loans.FindByID(ctx, id)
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
