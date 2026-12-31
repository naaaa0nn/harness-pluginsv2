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
	limit := errors.Define(errors.ErrPrecondition, "loan_limit", "借りられる冊数の上限に達した")
	malformed := errors.InField(errors.Define(errors.ErrInvalidInput, "malformed", "形式が不正"), "item_id")
	tests := []struct {
		id, name       string
		description    string
		err            error
		code           connect.Code
		status         int
		message        string
		shown          []string
		outcome, attrs string
		level          slog.Level
	}{
		{
			id: "71f0a1", name: "業務の拒否",
			description: `Given: 業務の拒否を受けた
When: 応答とログを決める
Then: 決まりの理由と文面で断る`,
			err:  limit,
			code: connect.CodeFailedPrecondition, status: 409, message: "借りられる冊数の上限に達した", shown: []string{"loan_limit"},
			outcome: "rejected", attrs: "[kind=precondition reason=loan_limit outcome_unknown=false]", level: slog.LevelInfo,
		},
		{
			id: "71f0a2", name: "重なった理由は、代表で応答し、内部の理由だけを除いて全部を載せる",
			description: `Given: 内部の理由と、二つの拒否が重なった
When: 応答とログを決める
Then: 種類の順で先の拒否を代表にし、内部の理由だけを除く`,
			err:  errors.All(errors.ErrInternal, limit, malformed),
			code: connect.CodeInvalidArgument, status: 400, message: "形式が不正", shown: []string{"item_id:malformed", "loan_limit"},
			outcome: "rejected", attrs: "[kind=invalid_input reason=malformed outcome_unknown=false]", level: slog.LevelInfo,
		},
		{
			id: "71f0a3", name: "内部エラーは、中身を応答に載せず、ログには残す",
			description: `Given: 保存値を復元できなかった
When: 応答とログを決める
Then: 応答は内部エラーだけにし、ログには場所を残す`,
			err:  errors.With(errors.Stored(malformed, "restore_item"), "item_id", "I1"),
			code: connect.CodeInternal, status: 500, message: "内部エラーが発生した", shown: []string{"internal"},
			outcome: "failed", attrs: "[kind=internal reason=stored_value_invalid outcome_unknown=false item_id=I1 failed_step=restore_item]", level: slog.LevelError,
		},
		{
			id: "71f0a4", name: "成否不明は、種類より優先し、操作ごとの確かめ方を載せる",
			description: `Given: コミットの応答が期限までに届かなかった
When: 応答とログを決める
Then: Unknown と、確かめ方を返す`,
			err:  errors.ConfirmBy(errors.OutcomeUnknown(errors.ErrTimeout), "borrow_unconfirmed", "一覧で確かめる"),
			code: connect.CodeUnknown, status: 500, message: "一覧で確かめる", shown: []string{"borrow_unconfirmed"},
			outcome: "unknown", attrs: "[kind=timeout reason=timeout outcome_unknown=true]", level: slog.LevelWarn,
		},
		{
			id: "71f0a6", name: "内側が作った connect.Error は、内部エラーになる",
			description: `Given: 内側の処理が connect.Error を返した
When: 応答とログを決める
Then: その Code を使わず、内部エラーにする`,
			err:  connect.NewError(connect.CodeNotFound, fmt.Errorf("x")),
			code: connect.CodeInternal, status: 500, message: "内部エラーが発生した", shown: []string{"internal"},
			outcome: "failed", attrs: "[kind=internal reason=unclassified outcome_unknown=false]", level: slog.LevelError,
		},
		{
			id: "71f0a7", name: "SQLSTATE を残す",
			description: `Given: 同時更新で取り消された
When: 応答とログを決める
Then: 競合として返し、ログに SQLSTATE を残す`,
			err:  fmt.Errorf("%w: %w", errors.ErrConflict, &pgconn.PgError{Code: "40001"}),
			code: connect.CodeAborted, status: 409, message: "同時更新で競合した", shown: []string{"conflict"},
			outcome: "failed", attrs: "[kind=conflict reason=conflict outcome_unknown=false sqlstate=40001]", level: slog.LevelInfo,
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
		description string
		situation   failure.Situation
		want, doubt slog.Level // 拒否と、成否不明
	}{
		{
			id: "c40d11", name: "応答した",
			description: `Given: 呼び出し元に応答した
When: 業務の拒否と、成否不明のレベルを決める
Then: 拒否は INFO、成否不明は WARN`,
			situation: failure.Answered, want: slog.LevelInfo, doubt: slog.LevelWarn,
		},
		{
			id: "c40d12", name: "次回の実行が拾う",
			description: `Given: 次回の実行が拾う
When: 業務の拒否と、成否不明のレベルを決める
Then: どちらも WARN`,
			situation: failure.NextRun, want: slog.LevelWarn, doubt: slog.LevelWarn,
		},
		{
			id: "c40d13", name: "あきらめた",
			description: `Given: 人が直すまで終わらない
When: 業務の拒否と、成否不明のレベルを決める
Then: どちらも ERROR`,
			situation: failure.GaveUp, want: slog.LevelError, doubt: slog.LevelError,
		},
		{
			id: "c40d14", name: "片付いた",
			description: `Given: 再試行で片付いた
When: 業務の拒否と、成否不明のレベルを決める
Then: 拒否は INFO、成否不明は WARN`,
			situation: failure.Settled, want: slog.LevelInfo, doubt: slog.LevelWarn,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, tt.want, limit.Level(tt.situation))
			assert.Equal(t, tt.doubt, unknown.Level(tt.situation))
		})
	}
}
