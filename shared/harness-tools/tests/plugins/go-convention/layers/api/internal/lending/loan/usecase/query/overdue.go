package query

import (
	"context"
	bookvo "example.com/library/api/internal/lending/book/domain/vo"
	"example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/internal/crosscutting/tx"
)

type Overdue struct {
	ID    vo.LoanID
	Title bookvo.Title
}

type OverdueReader interface {
	ListOverdue(ctx context.Context) ([]Overdue, error)
}

type ListOverdue struct {
	txm    tx.ReadManager
	reader OverdueReader
}

func (u ListOverdue) Execute(ctx context.Context) (list []Overdue, err error) {
	err = u.txm.Read(ctx, func(ctx context.Context) error {
		list, err = u.reader.ListOverdue(ctx)
		return err
	})
	return list, err
}
