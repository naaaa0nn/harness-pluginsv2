# HTTP で依頼した変更の成否をどこまで判断できるか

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
