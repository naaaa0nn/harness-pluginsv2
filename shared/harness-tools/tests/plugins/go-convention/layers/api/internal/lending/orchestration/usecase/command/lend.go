package command

import (
	bookdomain "example.com/library/api/internal/lending/book/domain"
	"example.com/library/api/internal/lending/loan/domain"
)

type Lend struct {
	loans domain.LoanRepository
	books bookdomain.Repository
}
