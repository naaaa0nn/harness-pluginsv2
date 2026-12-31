# 失敗の種類から応答と既定ログレベルを決める

## 応答とログレベルの対応表

一つの失敗を `failure.Of` で一度だけ判定し、応答もログもその結果から作る。`internal/crosscutting/failure` に置く。入口ごとに `errors.KindOf` を見て分けると、応答とログが食い違う。種類を足し忘れた対応表は、`closedtypes` が止める。

拒否が重なったときも、**応答には相手に知らせてよい理由だけを載せる。** `failure.Of` は失敗の理由をすべて調べ、いずれかの理由に `exceptions` で `shownAs` が指定されていれば、そのエラーに基づく応答で応答全体を置き換える。`errors.Reasons` の先頭の理由だけで例外を判定すると、応答に載るほかの理由や、成否の確認方法を案内する文面から、隠すべき事実が呼び出し元に伝わるためである。置き換えが無ければ、公開できる理由から `Kind` 順で応答の代表を選ぶ。元の理由はログで確認する。引き受けるのは、呼び出し元が一度に受け取れる理由が減ることである。

12 種類の既定の応答とログレベルは[失敗の種類](../../../../internal/failure-kinds/SKILL.md)が定める。以下は Go で一度だけ判定するための実装例である。

[処理の結末に応じたログレベルの規則](../../../../internal/operation-logs/SKILL.md)を `Failure.Level` に適用する。

```go
// Package failure は、失敗の種類から、応答とログレベルを決める。
package failure

type row struct {
	code    connect.Code
	status  int // Connect を使わない入口の HTTP のステータス
	level   slog.Level
	outcome string
}

const statusClientClosedRequest = 499

var table = map[errors.Kind]row{
	errors.ErrCanceled:        {connect.CodeCanceled, statusClientClosedRequest, slog.LevelInfo, "failed"},
	errors.ErrUnauthenticated: {connect.CodeUnauthenticated, http.StatusUnauthorized, slog.LevelInfo, "rejected"},
	errors.ErrForbidden:       {connect.CodePermissionDenied, http.StatusForbidden, slog.LevelInfo, "rejected"},
	errors.ErrInvalidInput:    {connect.CodeInvalidArgument, http.StatusBadRequest, slog.LevelInfo, "rejected"},
	errors.ErrNotFound:        {connect.CodeNotFound, http.StatusNotFound, slog.LevelInfo, "rejected"},
	errors.ErrAlreadyExists:   {connect.CodeAlreadyExists, http.StatusConflict, slog.LevelInfo, "rejected"},
	errors.ErrPrecondition:    {connect.CodeFailedPrecondition, http.StatusConflict, slog.LevelInfo, "rejected"},
	errors.ErrConflict:        {connect.CodeAborted, http.StatusConflict, slog.LevelInfo, "failed"},
	errors.ErrLimitReached:    {connect.CodeResourceExhausted, http.StatusTooManyRequests, slog.LevelInfo, "rejected"},
	errors.ErrTimeout:         {connect.CodeDeadlineExceeded, http.StatusGatewayTimeout, slog.LevelWarn, "failed"},
	errors.ErrUnavailable:     {connect.CodeUnavailable, http.StatusServiceUnavailable, slog.LevelWarn, "failed"},
	errors.ErrInternal:        {connect.CodeInternal, http.StatusInternalServerError, slog.LevelError, "failed"},
}

// exception は、対応表のとおりにしない失敗である。種類は変えず、見せ方かレベルだけを変える。
type exception struct {
	shownAs *errors.Error // 応答全体を置き換えるエラー
	level   *slog.Level
	why     string
}

// exceptions は、理由コードで指した例外のすべてである。ほかの場所では変えない。
var exceptions = map[string]exception{
	"loan_of_another_user": {
		shownAs: errors.Define(errors.ErrNotFound, "loan_not_found", "貸出が無い"),
		why:     "他人の貸出があることを知らせない",
	},
}

// Situation は、失敗した処理がこの後どうなるかである。知っているのは、処理の結末を決める箇所だけである。
type Situation struct{ v string }

var (
	Answered = Situation{"answered"} // 呼び出し元に応答した
	NextRun  = Situation{"next_run"} // 応答する相手はおらず、次回の実行が自動で拾う
	GaveUp   = Situation{"gave_up"}  // 応答する相手はおらず、人が直すまで終わらない
	Settled  = Situation{"settled"}  // 再試行で回復した、予定した停止で中断した、キューに戻した
)

// Failure は、一つの失敗を判定した結果である。
type Failure struct {
	err       error
	cause     *errors.Error   // 代表の理由。ログに出す
	shown     []*errors.Error // 応答に載せる理由。先頭が代表である
	unknown   bool
	exception exception
}

func Of(err error) Failure {
	reasons := errors.Reasons(err)
	reason, text, unknown := errors.Confirmation(err)
	f := Failure{err: err, cause: reasons[0], unknown: unknown, exception: exceptions[reasons[0].Reason()]}
	for _, cause := range reasons {
		if override := exceptions[cause.Reason()]; override.shownAs != nil {
			f.exception.shownAs, f.exception.why = override.shownAs, override.why
			f.shown = []*errors.Error{override.shownAs}
			return f
		}
	}
	switch {
	case unknown:
		f.shown = []*errors.Error{errors.Define(f.cause.Kind(), reason, text)}
	case f.cause.Kind() == errors.ErrInternal:
		f.shown = errors.Reasons(errors.ErrInternal)
	default: // 重なった理由のうち、内部の事情は載せない
		f.shown = slices.DeleteFunc(reasons, func(e *errors.Error) bool { return e.Kind() == errors.ErrInternal })
	}
	return f
}

func (f Failure) Code() connect.Code {
	if f.unknown && f.exception.shownAs == nil {
		return connect.CodeUnknown
	}
	return table[f.shown[0].Kind()].code
}

func (f Failure) Status() int {
	if f.unknown && f.exception.shownAs == nil {
		return http.StatusInternalServerError
	}
	return table[f.shown[0].Kind()].status
}

func (f Failure) Message() string          { return f.shown[0].Error() }
func (f Failure) Reasons() []*errors.Error { return f.shown }

func (f Failure) Outcome() string {
	if f.unknown {
		return "unknown"
	}
	return table[f.cause.Kind()].outcome
}

func (f Failure) Level(situation Situation) slog.Level {
	level := table[f.cause.Kind()].level
	if f.exception.level != nil {
		level = *f.exception.level
	}
	switch situation {
	case NextRun:
		level = max(level, slog.LevelWarn) // 「内部エラー」は、次回も同じ所で失敗する
	case GaveUp:
		level = slog.LevelError
	case Settled:
		level = slog.LevelInfo
	case Answered:
	}
	if f.unknown {
		return max(level, slog.LevelWarn)
	}
	return level
}

// Attrs は、どの入口のログにも同じ名前で付ける属性である。
func (f Failure) Attrs() []slog.Attr {
	attrs := []slog.Attr{
		slog.String("kind", f.cause.Kind().Name()), slog.String("reason", f.cause.Reason()), slog.Bool("outcome_unknown", f.unknown),
	}
	if f.exception.why != "" {
		attrs = append(attrs, slog.Bool("exception", true)) // 件数が増えたら、表か種類を見直す
	}
	if f.exception.shownAs != nil {
		reasons := errors.Reasons(f.err)
		if len(reasons) > 1 {
			codes := make([]string, 0, len(reasons))
			for _, reason := range reasons {
				codes = append(codes, reason.Reason())
			}
			attrs = append(attrs, slog.Any("reasons", codes))
		}
	}
	if state := rdb.SQLState(f.err); state != "" {
		attrs = append(attrs, slog.String("sqlstate", state))
	}
	for _, a := range errors.AttrsOf(f.err) {
		attrs = append(attrs, slog.String(a.Key, a.Value))
	}
	return attrs
}
```
