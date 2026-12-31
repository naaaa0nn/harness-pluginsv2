package query

import (
	"context"
	bookvo "example.com/library/internal/contexts/lending/domain/book/vo"
	"example.com/library/internal/contexts/lending/domain/loan/vo"
	"example.com/library/internal/contexts/lending/query/sqlcgen"
	"example.com/library/internal/contexts/lending/usecase/query"
	"example.com/library/internal/crosscutting/rdb"
)

type OverdueQuery struct{}

func (OverdueQuery) ListOverdue(context.Context) ([]query.Overdue, error) {
	row := sqlcgen.Row{ID: "loan-a"}
	id, err := vo.NewLoanID(row.ID)
	if err != nil {
		return nil, rdb.Translate(err)
	}
	return []query.Overdue{{ID: id, Title: bookvo.NewTitle("題名")}}, nil
}
