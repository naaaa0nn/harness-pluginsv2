// Package query は、読み取りのポートを満たす。
package query

import (
	"context"
	"log/slog"
	"uuid"

	loanvo "example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/query/sqlcgen"
	readusecase "example.com/library/api/internal/lending/loan/usecase/query"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/shared/vo"
)

var ErrStoredLoanCorrupted = errors.Define(errors.ErrInternal, "保存された貸出を復元できない")

type LoanQuery struct{ logger *slog.Logger }

func NewLoanQuery(logger *slog.Logger) *LoanQuery { return &LoanQuery{logger: logger} }

var _ readusecase.MyLoansReader = (*LoanQuery)(nil)

func (q *LoanQuery) ListDueSoonest(ctx context.Context, user vo.UserID) ([]readusecase.DueLoan, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return nil, err
	}
	rows, err := sqlcgen.New(executor).ListDueSoonest(ctx, rdb.UUIDColumn(user.Value()))
	if err != nil {
		return nil, rdb.Translate(ctx, err, nil)
	}
	return q.summaries(ctx, rows)
}

func loanRowToSummary(row sqlcgen.ListDueSoonestRow) (readusecase.DueLoan, error) {
	if !row.LoanID.Valid {
		return readusecase.DueLoan{}, ErrStoredLoanCorrupted.WithDetails(errors.Details{TargetKey: "loan_id", TargetID: row.LoanID.String(), FailedStep: "restore_loan"})
	}
	return readusecase.DueLoan{Loan: loanvo.NewLoanIDFromUUID(uuid.UUID(row.LoanID.Bytes)), Due: loanvo.NewDue(row.DueOn)}, nil
}
