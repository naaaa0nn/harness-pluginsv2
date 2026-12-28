# ログの属性と実装例

## 属性

氏名のように値だけで本人が分かる情報は出さず、許可した内部 ID を値オブジェクトから取り出す。

| キー | Go の型・値 | 値を設定する箇所 |
|---|---|---|
| `actor_type`、`actor_id` | `string`。種別は `user`、`service`、`scheduled_job`、`unauthenticated`。未認証なら ID を省略する | 認証が確認した内部 ID を設定する。受信境界は確認済みの送信元、ワーカーは組み立てで定めたジョブ名を使う |
| `on_behalf_of_id` | `string`。代理された主体の内部 ID | 代理関係を確認する認可処理 |
| `operation`、対象別の ID（`book_id` など） | `string`。操作名には Connect の `req.Spec().Procedure` を使える | 境界が操作名を、入力の変換や対象の解決を行う処理が検証済みの ID を設定する |
| `outcome` | `string`。`accepted`、`success`、`partial_success`、`rejected`、`failed`、`unknown` | 結果が確定した境界。成否が不明なら処理契約による照合の結果を使う |
| `error_category`、`reason`、`sqlstate` | `string`。分類、承認済みの固定理由コード、SQLSTATE | 分類と SQLSTATE は `log.ErrorAttrs`、理由は拒否・失敗の根拠を知る箇所。RPC で個別の理由が無い場合は公開 Code を使う |
| `request_id`、`operation_id` | `string`。呼び出し単位の ID と、受付以降をたどる処理 ID | 呼び出しの境界、処理の受付を確定する箇所 |
| `failed_step` | `string`。失敗箇所を指す定型値 | 具体エラーの発生箇所 |
| `duration_ms` | `int64` の経過ミリ秒 | 記録する境界 |
| `scope`、`processed_count`、`failed_count` | `string` の処理範囲、`int` の処理件数・失敗件数 | 手順が結果の型で返し、巡回境界が一件で記録する。一部成功の要約は INFO。対象別の失敗は処理した箇所で WARN または ERROR にし、同じ処理 ID を使う |

## 境界で属性を組み立てる

並行処理から同じ記録用の値を書き換えると、記録時に一部の属性が欠けたり、別の処理の値で上書きされたりする。

`Operation` は境界が操作ごとに作る。RPC では ctx から同じ値を取得し、interceptor と handler が同期的に更新する。goroutine を並行して動かす処理では、ログに必要な値を記録する側へ返し、その処理が記録する。

```go
type OperationID uuid.UUID

func (id OperationID) String() string { return uuid.UUID(id).String() }

type Operation struct {
	ActorType    string
	ActorID      string
	OnBehalfOfID string
	Name         string
	RequestID    string
	OperationID  OperationID
	Level        *slog.Level
	Target       slog.Attr // 固定キーと検証済みの ID
	Outcome      string
	Reason       string
}

type operationKey struct{}

func WithOperation(ctx context.Context, operation *Operation) context.Context {
	return context.WithValue(ctx, operationKey{}, operation)
}

func OperationFromContext(ctx context.Context) *Operation {
	if operation, ok := ctx.Value(operationKey{}).(*Operation); ok {
		return operation
	}
	return nil // 境界を通らない呼び出しでは、記録用の値が無い
}

func (o Operation) Attrs(duration time.Duration) []slog.Attr {
	attrs := []slog.Attr{
		slog.String("actor_type", o.ActorType),
		slog.String("operation", o.Name),
		slog.String("outcome", o.Outcome),
		slog.Int64("duration_ms", duration.Milliseconds()),
	}
	if o.RequestID != "" {
		attrs = append(attrs, slog.String("request_id", o.RequestID))
	}
	if o.OperationID != (OperationID{}) {
		attrs = append(attrs, slog.String("operation_id", o.OperationID.String()))
	}
	if o.ActorID != "" {
		attrs = append(attrs, slog.String("actor_id", o.ActorID))
	}
	if o.OnBehalfOfID != "" {
		attrs = append(attrs, slog.String("on_behalf_of_id", o.OnBehalfOfID))
	}
	if o.Target.Key != "" {
		attrs = append(attrs, o.Target)
	}
	if o.Reason != "" {
		attrs = append(attrs, slog.String("reason", o.Reason))
	}
	return attrs
}

// FailureDefaults は境界まで届いた失敗の運用上の既定を返す。
func FailureDefaults(err error) (string, slog.Level) {
	switch errors.Category(err) {
	case errors.ErrInvalidInput, errors.ErrUnauthenticated, errors.ErrForbidden,
		errors.ErrNotFound, errors.ErrAlreadyExists, errors.ErrPrecondition, errors.ErrUnimplemented:
		return "rejected", slog.LevelInfo
	case errors.ErrRateLimited, errors.ErrConflict, errors.ErrExhausted, errors.ErrTimeout, errors.ErrUnavailable:
		return "failed", slog.LevelWarn
	case errors.ErrOutcomeUnknown:
		return "unknown", slog.LevelError
	case errors.ErrCanceled:
		return "failed", slog.LevelInfo // 呼び出し元による中断
	default:
		return "failed", slog.LevelError
	}
}

func (o *Operation) Finish(err error) slog.Level {
	outcome, level := "success", slog.LevelInfo
	if err != nil {
		outcome, level = FailureDefaults(err)
	}
	if o.Outcome == "" {
		o.Outcome = outcome
	}
	if o.Level != nil {
		level = *o.Level
	}
	return level
}

func ErrorAttrs(err error) []slog.Attr {
	if err == nil {
		return nil
	}
	class := errors.Category(err)
	attrs := []slog.Attr{slog.String("error_category", class.Error())}
	details := errors.DetailsOf(err)
	if details.TargetKey != "" && details.TargetID != "" {
		attrs = append(attrs, slog.String(details.TargetKey, details.TargetID))
	}
	if details.FailedStep != "" {
		attrs = append(attrs, slog.String("failed_step", details.FailedStep))
	}
	if state := rdb.SQLState(err); state != "" {
		attrs = append(attrs, slog.String("sqlstate", state))
	}
	return attrs
}
```

## 受信境界とワーカーの記録

受付と完了の記録が別々の呼び出し ID だけを持つと、受け取った要求が後で処理されたかを追えない。

受信境界は、送信元の認証と対象 ID の変換を終え、受信の処理契約に沿って結果を確定した時点で記録する。この例では受付が確定したので INFO にする。依頼に保存した処理 ID を、ワーカーの完了記録にも渡す。

```go
delivery := log.Operation{
	ActorType: "service",
	ActorID:   senderID,
	Name:      "notice.receive",
	RequestID: requestID,
	OperationID: operationID,
	Target:    slog.String("notice_id", noticeID),
	Outcome:   "accepted",
}
logger.LogAttrs(ctx, slog.LevelInfo, "通知の受け取りを確定した", delivery.Attrs(elapsed)...)
```

巡回の境界は、手順が返した範囲と件数で要約を一件記録する。一部成功の要約は INFO で残し、個別の失敗は同じ処理 ID を付けて対応に応じた WARN または ERROR で記録する。

```go
result, err := publisher.Execute(ctx, operationID)
sweep := log.Operation{
	ActorType: "scheduled_job",
	ActorID:   "overdue_notices",
	Name:      "notice.sweep",
	RequestID: sweepID,
	OperationID: operationID,
}
if err == nil && result.FailedCount > 0 {
	sweep.Outcome = "partial_success"
	if result.FailedCount == result.ProcessedCount {
		sweep.Outcome = "failed"
	}
}
level := sweep.Finish(err)
attrs := append(sweep.Attrs(elapsed), log.ErrorAttrs(err)...)
logger.LogAttrs(ctx, level, "延滞通知の巡回結果を記録した", append(attrs,
	slog.String("scope", result.Scope), slog.Int("processed_count", result.ProcessedCount),
	slog.Int("failed_count", result.FailedCount))...)
```
