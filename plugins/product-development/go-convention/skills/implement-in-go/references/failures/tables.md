# 種類から応答とログレベルを決め、外部エラーを種類に翻訳する

## 応答とログレベルの対応表

一つの失敗を `failure.Of` で一度だけ判定し、応答もログもその結果から作る。`internal/crosscutting/failure` に置く。入口ごとに `errors.KindOf` を見て分けると、応答とログが食い違う。種類を足し忘れた対応表は、`closedtypes` が止める。

拒否が重なったときも、**応答には相手に知らせてよい理由だけを載せる。** `failure.Of` は失敗の理由をすべて調べ、いずれかの理由に `exceptions` で `shownAs` が指定されていれば、そのエラーに基づく応答で応答全体を置き換える。`errors.Reasons` の先頭の理由だけで例外を判定すると、応答に載るほかの理由や、成否の確認方法を案内する文面から、隠すべき事実が呼び出し元に伝わるためである。置き換えが無ければ、公開できる理由から `Kind` 順で応答の代表を選ぶ。元の理由はログで確認する。引き受けるのは、呼び出し元が一度に受け取れる理由が減ることである。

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

## 変更を依頼した後の失敗

外部へ変更を送った後の時間切れと切断を「時間切れ」だけで返すと、呼び出し元は成立していないと判断して再送する。**変更が成立していない証拠が無ければ、`errors.OutcomeUnknown` で印を付ける。** 変更が成立していない証拠になるのは、要求の全体を通して一度も接続を得られなかったことと、相手が変更の不成立を保証する応答だけである。5xx は証拠にしない。

**最後に返ったエラーが接続の失敗でも、届いていないとは限らない。** `http.Client.Do` は、一度の呼び出しで何度も接続しうる。リダイレクトを追った先に接続できない時も、`Idempotency-Key` を付けた要求が切断され、[`Transport` が自動で送り直した](https://pkg.go.dev/net/http#Transport)接続に失敗した時も、最初の相手には要求が届いている。だから、接続を得たかを `httptrace` で記録し、一度も得ていない時だけ印を外す。

```go
// withConnected は、要求が接続を一度でも得たかを記録する ctx を返す。リダイレクト先と自動の再試行の接続も、同じ所に記録する。
func withConnected(ctx context.Context) (context.Context, *atomic.Bool) {
	var connected atomic.Bool
	return httptrace.WithClientTrace(ctx, &httptrace.ClientTrace{
		GotConn: func(httptrace.GotConnInfo) { connected.Store(true) },
	}), &connected
}

// sendFailure は、変更を依頼した HTTP の呼び出しが返したエラーを翻訳する。connected は、withConnected の ctx で送った後の値である。
func sendFailure(err error, connected bool) error {
	kind := errors.ErrUnavailable
	if timeout, ok := errors.AsType[net.Error](err); ok && timeout.Timeout() {
		kind = errors.ErrTimeout
	}
	if errors.Is(err, context.Canceled) {
		kind = errors.ErrCanceled
	}
	translated := fmt.Errorf("%w: %w", kind, err)
	if op, ok := errors.AsType[*net.OpError](err); ok && op.Op == "dial" && !connected {
		return translated // どの相手にも接続できていないので、届いていない
	}
	return errors.OutcomeUnknown(translated)
}
```

## PostgreSQL の翻訳表

`rdb.Translate` は、pgx のエラーを、SQLSTATE のコードか先頭二桁のクラスで種類へ翻訳する。

**書き込みの `COMMIT` を送った後の失敗は、この表より先に `tx.Manager` が[不成立の証拠](../crosscutting/contracts-overview.md#3-分からないことを成功とも失敗とも言わない)を見る。** 証拠が無ければ成否不明の印を付け、サーバーが SQLSTATE で断った時だけ、この表の種類を印無しで返す。`Translate` に渡るエラーだけでは、送った後かが分からないからである。`pgconn.SafeToRetry` は、送った後の切断でも `true` を返すことがあるので、使わない。同じ原因は、文の実行で起きても、コミットで起きても、同じ種類にする。

| 事象 | 種類 |
|---|---|
| 直列化の失敗（40001）、デッドロック（40P01）、ロックを取れない（55P03） | 同時更新で競合した |
| 接続の例外と切断（08000、08006、08001、08003）、サーバーの停止（57P01、57P02、57P03、57P05）、pgx の切断（`io.ErrUnexpectedEOF`、閉じたプール、`pgconn.ErrConnClosed`）、呼び出し側の ctx が生きているときの接続の確立の失敗、資源の不足（クラス53） | いまは利用できない |
| pgx の期限切れ（`pgconn.Timeout`） | 時間切れ |
| トランザクションの結果が不明（08007、40003） | いまは利用できない、成否不明の印を付ける |
| DB の削除（57P04）、接続を拒まれた（08004）、DB が無い（3D000）、権限の不足（42501）、テーブルが無い（42P01）、認証の失敗（クラス28）、I/O とデータの破損（クラス58、XX） | 内部エラー |
| `Constraints` に載せた制約の違反（一意 23505、外部キー 23503、CHECK 23514） | 載せた具体エラー |
| `Constraints` に載っていない制約の違反と、その他のクラス23（NOT NULL の違反など）、プロトコルの違反（08P01）、データの例外（クラス22）、SQL の誤り（クラス42の残り）、読み取り専用トランザクションに対する書き込み（25006） | 種類を付けない。境界で「内部エラー」、`unclassified` になる（実装の間違い） |
| クエリのキャンセル（57014） | ctx が終了していればその理由に翻訳し、終了していなければ種類を付けずに返す |
| 行が無い（`pgx.ErrNoRows`） | 存在しない |

`tx.ReadManager` の中で書き込むと、ロールの権限より先に `READ ONLY` が 25006 で拒む。42501 が出たら、読み取りに必要な権限の不足を調べる。

制約違反で返す結果は、その制約が保証する業務の決まりに従って決める。リポジトリは制約名と具体エラー（業務上の拒否、「すでに存在する」、「同時更新で競合した」など）の対応を `Constraints` に持つ。

対応する具体エラーが未決の制約違反は `Constraints` に載せず、種類を付けずに返す。同じ集約の同じ version を二重に追加したことを示す制約違反は、合意済みの競合時の結果に翻訳する。
