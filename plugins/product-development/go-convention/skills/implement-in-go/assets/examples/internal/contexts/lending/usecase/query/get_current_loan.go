package query

import (
	"context"

	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// GetCurrentLoanUsecase は、返す前に、蔵書の今の貸出を返す。
type GetCurrentLoanUsecase struct {
	tx    *tx.ReadManager
	items ItemQueryService
}

func NewGetCurrentLoanUsecase(m *tx.ReadManager, items ItemQueryService) *GetCurrentLoanUsecase {
	return &GetCurrentLoanUsecase{tx: m, items: items}
}

func (u *GetCurrentLoanUsecase) Execute(ctx context.Context, item sharedvo.ItemID) (CurrentLoan, error) {
	return u.tx.Read(ctx, readTxOptions, func(ctx context.Context) (CurrentLoan, error) {
		return u.items.FindCurrentLoan(ctx, item)
	})
}
