package orchestration

import (
	"example.com/library/internal/contexts/lending/domain/book"
	"example.com/library/internal/contexts/lending/domain/loan"
)

type Lend struct {
	loans loan.LoanRepository
	books book.Repository
}
