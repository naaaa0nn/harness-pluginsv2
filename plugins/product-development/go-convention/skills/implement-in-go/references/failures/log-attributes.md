# ログの属性を決め、境界で組み立てる

## 属性

氏名のように値だけで本人が分かる情報は出さず、許可した内部 ID を値オブジェクトから取り出す。

| キー | Go の型・値 | 値を設定する箇所 |
|---|---|---|
| `actor_type`、`actor_id` | `string`。種別は `user`、`service`、`scheduled_job`、`unauthenticated`。未認証なら ID を省略する | 認証が確認した内部 ID を設定する。受信境界は確認済みの送信元、ワーカーは組み立てで定めたジョブ名を使う |
| `on_behalf_of_id` | `string`。代理された主体の内部 ID | 代理関係を確認する認可処理 |
| `operation`、対象別の ID（`item_id` など） | `string`。操作名には Connect の `req.Spec().Procedure` を使える | 境界が操作名を、入力の変換や対象の解決を行う処理が検証済みの ID を設定する |
| `outcome` | `string`。`accepted`、`success`、`partial_success`、`rejected`、`failed`、`unknown` | 処理結果を判定した境界。処理契約に従って照合できた場合はその結果を使い、成否が不明のままなら `unknown` を使う |
| `kind`、`reason`、`outcome_unknown`、`sqlstate`、`exception` | 種類の名前、理由コード、SQLSTATE は `string`、成否不明か、[応答とログレベルの対応表](failure-responses.md#応答とログレベルの対応表)の例外に当たったかは `bool` | ログに付けるこの行の属性は、`failure.Of(err).Attrs()` だけが返す |
| `request_id`、`operation_id` | `string`。呼び出し単位の ID と、受付以降をたどる処理 ID | 呼び出しの境界、処理の受付を確定する箇所 |
| `failed_step` | `string`。失敗箇所を指す定型値 | `errors.Stored`。ほかの失敗では、箇所を知る層が `errors.With` で付ける |
| `duration_ms` | `int64` の経過ミリ秒 | 記録する境界 |
| `scope`、`processed_count`、`failed_count` | `string` の処理範囲、`int` の処理件数・失敗件数 | 巡回処理は処理範囲と件数を結果の型で返し、呼び出し元が一つの要約ログに記録する。一部成功の要約は INFO。対象別の失敗は処理した箇所で記録し、同じ処理 ID を使う |

## 境界で属性を組み立てる

並行処理から同じ記録用の値を書き換えると、記録時に一部の属性が欠けたり、別の処理の値で上書きされたりする。

`Operation` は境界が操作ごとに作る。RPC では interceptor が `WithOperation` で `Operation` を ctx に格納し、interceptor と handler が同じ `Operation` を同期的に更新する。goroutine を並行して動かす処理では、ログに必要な値を記録する側へ返し、その処理が記録する。

```go
type OperationID uuid.UUID

func (id OperationID) Value() uuid.UUID { return uuid.UUID(id) }

type Operation struct {
	ActorType    string
	ActorID      string
	OnBehalfOfID string
	Name         string
	RequestID    string
	OperationID  OperationID
	Target       slog.Attr // 固定キーと検証済みの ID
	Outcome      string // 失敗では failure.Failure の Outcome を入れる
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
		attrs = append(attrs, slog.String("operation_id", o.OperationID.Value().String()))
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
	return attrs
}
```

## 受信境界とワーカーの記録

受付と完了の記録が別々の呼び出し ID だけを持つと、受け取った要求が後で処理されたかを追えない。

受信境界は、送信元の認証と対象 ID の変換を終え、受信の処理契約に沿って結果を確定した時点で記録する。この例では受付が確定したので INFO にする。ワーカーは、非同期処理の依頼に保存した処理 ID を完了ログの `operation_id` に設定する。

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

巡回処理の呼び出し元は、巡回処理が返した範囲と件数を一つの要約ログに記録する。一部成功の要約は INFO で残し、個別の失敗は同じ処理 ID を付けて記録する。次の例は、失敗した対象を次の巡回が自動で拾うと処理契約で決まっているので、`f.Level` に `failure.NextRun` を渡す。拾われず、人が直すなら `failure.GaveUp` を渡す（[レベルを変える条件](../../../../internal/operation-logs/SKILL.md#4-レベルは受け取った人にしてほしいことで決める)）。

```go
result, err := publisher.Execute(ctx, operationID)
sweep := log.Operation{
	ActorType: "scheduled_job",
	ActorID:   "overdue_notices",
	Name:      "notice.sweep",
	RequestID: sweepID,
	OperationID: operationID,
}
level, failed := slog.LevelInfo, []slog.Attr(nil)
switch {
case err != nil:
	f := failure.Of(err)
	level, failed, sweep.Outcome = f.Level(failure.NextRun), f.Attrs(), f.Outcome()
case result.FailedCount == 0:
	sweep.Outcome = "success"
case result.FailedCount == result.ProcessedCount:
	sweep.Outcome = "failed"
default:
	sweep.Outcome = "partial_success"
}
logger.LogAttrs(ctx, level, "延滞通知の巡回結果を記録した", append(append(sweep.Attrs(elapsed), failed...),
	slog.String("scope", result.Scope), slog.Int("processed_count", result.ProcessedCount),
	slog.Int("failed_count", result.FailedCount))...)
```
