package command

import (
	feedomain "example.com/library/api/internal/billing/fee/domain"
	feevo "example.com/library/api/internal/billing/fee/domain/vo"
	bookdomain "example.com/library/api/internal/lending/book/domain"
	"example.com/library/api/internal/lending/loan/domain"
)

type Lend struct {
	loans domain.LoanRepository
	books bookdomain.Repository
	fees  feedomain.Repository // 別の業務文脈の集約も、一緒に確定する
	fee   feevo.FeeID
}
