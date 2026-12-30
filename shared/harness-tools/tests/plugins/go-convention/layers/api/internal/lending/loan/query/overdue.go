package query

import (
	"context"
	bookvo "example.com/library/api/internal/lending/book/domain/vo"
	"example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/query/sqlcgen"
	"example.com/library/api/internal/lending/loan/usecase/query"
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
