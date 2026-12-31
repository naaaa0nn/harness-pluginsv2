package orchestration

import (
	"example.com/library/internal/contexts/lending/domain/book"
	"example.com/library/internal/contexts/lending/domain/loan"
	"example.com/library/internal/crosscutting/clock"
)

type Lend struct {
	loans loan.LoanRepository
	books book.Repository
	clock clock.Clock
}
