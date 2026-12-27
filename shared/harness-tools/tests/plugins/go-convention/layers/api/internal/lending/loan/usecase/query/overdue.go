package query

import (
	"context"
	bookvo "example.com/library/api/internal/lending/book/domain/vo"
	"example.com/library/api/internal/lending/loan/domain/vo"
)

type Overdue struct {
	ID    vo.LoanID
	Title bookvo.Title
}

type OverdueReader interface {
	ListOverdue(ctx context.Context) ([]Overdue, error)
}
