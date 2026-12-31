package lending

import (
	"context"
	"example.com/library/api/internal/auth"
	"example.com/library/api/internal/handler/lending/dto"
	"example.com/library/gen/lendingv1"
	"example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/contexts/lending/usecase/query"
	"example.com/library/internal/crosscutting/clock"
)

type ReturnBook struct {
	usecase command.ReturnBook
	list    query.ListOverdue
	clock   clock.Clock
	auth    auth.TokenVerifier
}

func (h ReturnBook) Handle(ctx context.Context, req lendingv1.Loan) error {
	id, err := dto.LoanToLoanID(req)
	if err != nil {
		return err
	}
	return h.usecase.Execute(ctx, id)
}
