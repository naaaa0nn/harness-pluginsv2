package failure_test

import (
	"fmt"
	"log/slog"
	"testing"

	"connectrpc.com/connect"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/stretchr/testify/assert"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/failure"
)

func TestOf(t *testing.T) {
	t.Parallel()
	limit := errors.Define(errors.ErrPrecondition, "loan_limit", "貸出上限に達した")
	malformed := errors.InField(errors.Define(errors.ErrInvalidInput, "malformed", "形式が不正"), "book_id")
	another := errors.Define(errors.ErrForbidden, "loan_of_another_user", "他人の貸出を返す")
	tests := []struct {
		id, name       string
		err            error
		code           connect.Code
		status         int
		message        string
		shown          []string
		outcome, attrs string
		level          slog.Level
	}{
		{
			"71f0a1", "業務の拒否", limit, connect.CodeFailedPrecondition, 409, "貸出上限に達した", []string{"loan_limit"},
			"rejected", "[kind=precondition reason=loan_limit outcome_unknown=false]", slog.LevelInfo,
		},
		{
			"71f0a2", "重なった理由は、代表で応答し、内部の理由だけを除いて全部を載せる", errors.All(errors.ErrInternal, limit, malformed), connect.CodeInvalidArgument, 400, "形式が不正", []string{"book_id:malformed", "loan_limit"},
			"rejected", "[kind=invalid_input reason=malformed outcome_unknown=false]", slog.LevelInfo,
		},
		{
			"71f0a3", "内部エラーは、中身を応答に載せず、ログには残す", errors.With(errors.Stored(malformed, "restore_loan"), "loan_id", "L1"), connect.CodeInternal, 500, "内部エラーが発生した", []string{"internal"},
			"failed", "[kind=internal reason=stored_value_invalid outcome_unknown=false loan_id=L1 failed_step=restore_loan]", slog.LevelError,
		},
		{
			"71f0a4", "成否不明は、種類より優先し、操作ごとの確かめ方を載せる", errors.ConfirmBy(errors.OutcomeUnknown(errors.ErrTimeout), "borrow_unconfirmed", "一覧で確かめる"), connect.CodeUnknown, 500, "一覧で確かめる", []string{"borrow_unconfirmed"},
			"unknown", "[kind=timeout reason=timeout outcome_unknown=true]", slog.LevelWarn,
		},
		{
			"71f0a5", "例外は、見せ方だけを変え、ログには元の種類を残す", another, connect.CodeNotFound, 404, "貸出が無い", []string{"loan_not_found"},
			"rejected", "[kind=forbidden reason=loan_of_another_user outcome_unknown=false exception=true]", slog.LevelInfo,
		},
		{
			"71f0a6", "内側が作った connect.Error は、内部エラーになる", connect.NewError(connect.CodeNotFound, fmt.Errorf("x")), connect.CodeInternal, 500, "内部エラーが発生した", []string{"internal"},
			"failed", "[kind=internal reason=unclassified outcome_unknown=false]", slog.LevelError,
		},
		{
			"71f0a7", "SQLSTATE を残す", fmt.Errorf("%w: %w", errors.ErrConflict, &pgconn.PgError{Code: "40001"}), connect.CodeAborted, 409, "同時更新で競合した", []string{"conflict"},
			"failed", "[kind=conflict reason=conflict outcome_unknown=false sqlstate=40001]", slog.LevelInfo,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			f := failure.Of(tt.err)
			var shown []string
			for _, r := range f.Reasons() {
				if r.Field() != "" {
					shown = append(shown, r.Field()+":"+r.Reason())
					continue
				}
				shown = append(shown, r.Reason())
			}
			assert.Equal(t, tt.code, f.Code())
			assert.Equal(t, tt.status, f.Status())
			assert.Equal(t, tt.message, f.Message())
			assert.Equal(t, tt.shown, shown)
			assert.Equal(t, tt.outcome, f.Outcome())
			assert.Equal(t, tt.attrs, fmt.Sprint(f.Attrs()))
			assert.Equal(t, tt.level, f.Level(failure.Answered))
		})
	}
}

func TestFailureLevel(t *testing.T) {
	t.Parallel()
	limit, unknown := failure.Of(errors.ErrPrecondition), failure.Of(errors.OutcomeUnknown(errors.ErrCanceled))
	assert.Equal(t, slog.LevelError, failure.Of(errors.ErrInternal).Level(failure.NextRun))
	tests := []struct {
		id, name    string
		situation   failure.Situation
		want, doubt slog.Level // 拒否と、成否不明
	}{
		{"c40d11", "応答した", failure.Answered, slog.LevelInfo, slog.LevelWarn},
		{"c40d12", "次回の実行が拾う", failure.NextRun, slog.LevelWarn, slog.LevelWarn},
		{"c40d13", "あきらめた", failure.GaveUp, slog.LevelError, slog.LevelError},
		{"c40d14", "片付いた", failure.Settled, slog.LevelInfo, slog.LevelWarn},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, tt.want, limit.Level(tt.situation))
			assert.Equal(t, tt.doubt, unknown.Level(tt.situation))
		})
	}
}
