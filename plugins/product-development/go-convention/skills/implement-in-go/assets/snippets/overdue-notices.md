# 断片：延滞の通知を発行し、外部サービスへ送る

集約を使わない手順の usecase と、外部サービスを呼ぶ実装を示す。[図書館の貸出の見本](../examples/docs/実装の読み方.md)には延滞の通知が無いので、見本のプロジェクトには含めず、ここに断片だけを置く。

## 手順の usecase：要求の回収、送信、記録

置き場は、`internal/contexts/lending/usecase/procedure/notices` である。

`Claim` は、送信済みの記録が無く、リースが切れた要求のリースを取得する。送信先は同じ冪等キーでの重複を防ぐので、`PublishOverdueNoticesUsecase` は成否不明の要求も、リースが切れたら同じキーで再送して完了させる。

`Claim` は別の中継ワーカーが同じ要求のリースを先に取得した場合だけ `ErrNoticeAlreadyClaimed` を返す。巡回はその候補を飛ばす。送信先が対象の通知だけを拒否して `ErrNoticeDestinationRejected` になったときも、巡回は次の候補へ進む。拒否された通知は次の巡回で再処理するので、個別の失敗ログのレベルは `f.Level(failure.NextRun)` で決め、ログには巡回の処理 ID を付ける。

```go
// OverdueNoticeRepository は、延滞の通知の要求を回収し、結果を記録する。
type OverdueNoticeRepository interface {
	// ListClaimable は、候補を読むだけで、ロックしない。回収できるかは、Claim が一件ずつ確かめる。
	ListClaimable(ctx context.Context, batch contract.BatchSize) ([]contract.ClaimCandidate, error)
	// Claim は、書き込みだが、取得したリースを返す。リースは DB で初めて決まり、送信と記録に要るからである。
	Claim(ctx context.Context, relay contract.RelayID, c contract.ClaimCandidate) (contract.Claim, error)
	ApplySucceeded(ctx context.Context, claim contract.Claim) error
}

// NoticePublisher は、通知を外部へ送る。
type NoticePublisher interface {
	Publish(ctx context.Context, id contract.RequestID, notice contract.Notice) error
}

var ErrNoticeDestinationRejected = errors.Define(errors.ErrPrecondition, "notice_destination_rejected", "送信先が通知を拒否した")

var ErrNoticeAlreadyClaimed = errors.Define(errors.ErrConflict, "notice_already_claimed", "別の中継が通知を回収した")

// listTxOptions は、一つの文で候補を読む。読んだ後に別の中継が回収した候補は、Claim が断る。
var listTxOptions = tx.Options{Isolation: tx.ReadCommitted}

// PublishOverdueNoticesUsecase は、延滞の通知の要求を一件ずつ回収し、送り、記録する。
type PublishOverdueNoticesUsecase struct {
	tx        *tx.Manager
	reads     *tx.ReadManager
	requests  OverdueNoticeRepository // 手順の usecase が定義する interface
	publisher NoticePublisher       // 手順の usecase が定義する、外部へ送る interface。送った後の時間切れと切断には、成否不明の印を付けて返す
	logger    *slog.Logger
	relay     contract.RelayID
	batch     contract.BatchSize
}

type SweepResult struct {
	Scope string
	ProcessedCount, FailedCount int
}

func (u *PublishOverdueNoticesUsecase) Execute(ctx context.Context, operationID log.OperationID) (SweepResult, error) {
	result := SweepResult{Scope: "overdue_notices"}
	candidates, err := u.reads.Read(ctx, listTxOptions, func(ctx context.Context) ([]contract.ClaimCandidate, error) {
		return u.requests.ListClaimable(ctx, u.batch)
	})
	if err != nil {
		return result, err
	}
	for _, c := range candidates {
		if err := ctx.Err(); err != nil {
			return result, err
		}
		err := u.publishOne(ctx, c)
		if ctx.Err() == nil && errors.Is(err, ErrNoticeAlreadyClaimed) {
			continue
		}
		result.ProcessedCount++
		if err == nil {
			continue
		}
		if !errors.Is(err, errors.ErrOutcomeUnknown) {
			result.FailedCount++
		}
		if ctx.Err() != nil {
			return result, err
		}
		if !errors.Is(err, ErrNoticeDestinationRejected) {
			return result, err
		}
		f := failure.Of(err)
		attrs := append(f.Attrs(),
			slog.String("actor_type", "scheduled_job"),
			slog.String("actor_id", "overdue_notices"),
			slog.String("operation", "notice.publish"),
			slog.String("operation_id", operationID.Value().String()),
			slog.String("notice_request_id", c.RequestID().Value()),
			slog.String("outcome", f.Outcome()),
		)
		u.logger.LogAttrs(ctx, f.Level(failure.NextRun), "この通知の送信が拒否されたため次へ進む", attrs...)
	}
	return result, nil
}

// publishOne は、回収と記録をそれぞれのトランザクションでコミットし、送るのはその間の外で行う。
func (u *PublishOverdueNoticesUsecase) publishOne(ctx context.Context, c contract.ClaimCandidate) error {
	claim, err := u.tx.Run(ctx, claimTxOptions, func(ctx context.Context) (contract.Claim, error) {
		return u.requests.Claim(ctx, u.relay, c)
	})
	if err != nil {
		return err
	}
	if err := u.publisher.Publish(ctx, claim.RequestID(), claim.Notice()); err != nil {
		return err
	}
	_, err = u.tx.Run(ctx, recordTxOptions, func(ctx context.Context) (struct{}, error) {
		return struct{}{}, u.requests.ApplySucceeded(ctx, claim)
	})
	return err
}
```

この断片のテストは、送信の応答を翻訳する所までである。手順のテストには、少なくとも次の一件を置く。確かめ方は[Go で検証する](../../../verify-in-go/SKILL.md#どのディレクトリで何をテストするか)に従う。

| 前提 | 順序 | 見ること |
|---|---|---|
| 未送信の要求が一件ある | 相手が受理した後、`ApplySucceeded` だけを失敗させる。リースが切れてから、もう一度巡回する | 相手は同じ冪等キーの要求を二度受け取り、送信済みの記録は一件だけ残る |

## 外部サービスを呼ぶ実装：`internal/contexts/lending/external/mail`

手順の usecase が定義した `NoticePublisher` を、`external/{相手}` で実装する。URL、要求の形、応答の意味は、相手の API の仕様から取る。

**相手の応答を、呼ぶ側が決めた error に翻訳する。** 拒否、成否不明の印、種類の決め方は、[HTTP で依頼した変更の成否](../../references/failures/http-change-outcome.md)に従う。

```go
// Publisher は、延滞の通知をメールの配信サービスへ送る。
type Publisher struct {
	client   *http.Client // 期限は、組み立てる側が決める
	endpoint string
}

func NewPublisher(client *http.Client, endpoint string) *Publisher {
	direct := *client
	// リダイレクトを追うと、POST が本文の無い GET に変わり、転送先の 200 を成功と取り違える。
	direct.CheckRedirect = func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }
	return &Publisher{client: &direct, endpoint: endpoint}
}

var _ notices.NoticePublisher = (*Publisher)(nil)

type sendRequest struct {
	Body string `json:"body"`
}

func (p *Publisher) Publish(ctx context.Context, id contract.RequestID, notice contract.Notice) error {
	body, err := json.Marshal(sendRequest{Body: notice.Body()})
	if err != nil {
		return err
	}
	ctx, connected := withConnected(ctx)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, p.endpoint, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Idempotency-Key", id.Value()) // 同じ要求の再送を、相手が二通にしない
	res, err := p.client.Do(req)
	if err != nil {
		return sendFailure(err, connected.Load())
	}
	defer func() { _ = res.Body.Close() }() // 応答の本文は使わない
	return statusToError(res.StatusCode)
}

func statusToError(status int) error {
	switch {
	case status >= 200 && status < 300:
		return nil
	case status == http.StatusUnprocessableEntity: // 相手の仕様が、送っていないことを保証する
		return notices.ErrNoticeDestinationRejected
	case status >= 400 && status < 500 && status != http.StatusRequestTimeout && status != http.StatusConflict && status != http.StatusTooManyRequests: // こちらの要求か認証情報の誤りで、待っても直らない。409 は、同じ冪等キーの要求を処理中という答えで、待てば解消する
		return errors.With(errors.OutcomeUnknown(errors.ErrInternal), "http_status", strconv.Itoa(status))
	default:
		return errors.With(errors.OutcomeUnknown(errors.ErrUnavailable), "http_status", strconv.Itoa(status))
	}
}
```

`withConnected` と `sendFailure` は、接続を一度も得られなかった失敗だけを「届いていない」とする（[変更を依頼した後の失敗](../../references/failures/http-change-outcome.md)）。

## テスト：相手を `httptest.Server` にする

```go
package mail_test

func TestPublisherPublish(t *testing.T) {
	t.Parallel()
	id, err := contract.NewRequestID("request-1")
	require.NoError(t, err)

	tests := []struct {
		id, name, description string
		status                int
		wantErr               error
		wantUnknown           bool
	}{
		{
			id:   "4f02b1",
			name: "受け付けられた通知は成功する",
			description: `Given: 相手が 202 を返す
When: 通知を送る
Then: 成功し、本文と冪等キーが届いている`,
			status: http.StatusAccepted,
		},
		{
			id:   "4f02b2",
			name: "宛先の拒否は、送っていないと分かる",
			description: `Given: 相手が 422 を返す
When: 通知を送る
Then: 送信先が拒否したことを返し、成否不明の印は付かない`,
			status: http.StatusUnprocessableEntity, wantErr: notices.ErrNoticeDestinationRejected,
		},
		{
			id:   "4f02b3",
			name: "相手の障害では、送ったかが分からない",
			description: `Given: 相手が 500 を返す
When: 通知を送る
Then: いまは利用できないことを、成否不明の印を付けて返す`,
			status: http.StatusInternalServerError, wantErr: errors.ErrUnavailable, wantUnknown: true,
		},
		{
			id:   "4f02b4",
			name: "リダイレクトを、送信の成功と取り違えない",
			description: `Given: 相手が 302 を返し、転送先は 200 を返す
When: 通知を送る
Then: 転送先を追わず、成否不明の印を付けて返す`,
			status: http.StatusFound, wantErr: errors.ErrUnavailable, wantUnknown: true,
		},
		{
			id:   "4f02b5",
			name: "認証情報の誤りは、待てば直る失敗にしない",
			description: `Given: 相手が 401 を返す
When: 通知を送る
Then: 内部エラーを、成否不明の印を付けて返す`,
			status: http.StatusUnauthorized, wantErr: errors.ErrInternal, wantUnknown: true,
		},
		{
			id:   "4f02b6",
			name: "送りすぎの拒否は、待てば直る失敗にする",
			description: `Given: 相手が 429 を返す
When: 通知を送る
Then: いまは利用できないことを、成否不明の印を付けて返す`,
			status: http.StatusTooManyRequests, wantErr: errors.ErrUnavailable, wantUnknown: true,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			type received struct{ method, key, body string }
			requests := make(chan received, 1)
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.URL.Path == "/moved" {
					return // 200 を返す
				}
				body, err := io.ReadAll(r.Body)
				if err != nil {
					w.WriteHeader(http.StatusBadRequest)
					return
				}
				requests <- received{r.Method, r.Header.Get("Idempotency-Key"), string(body)}
				w.Header().Set("Location", "/moved")
				w.WriteHeader(tt.status)
			}))
			t.Cleanup(server.Close)
			sut := mail.NewPublisher(&http.Client{Timeout: 5 * time.Second}, server.URL)

			err := sut.Publish(t.Context(), id, contract.NewNotice("返却期限を過ぎています"))

			require.ErrorIs(t, err, tt.wantErr)
			assert.Equal(t, tt.wantUnknown, errors.Is(err, errors.ErrOutcomeUnknown))
			got := <-requests
			assert.Equal(t, http.MethodPost, got.method)
			assert.Equal(t, "request-1", got.key)
			assert.JSONEq(t, `{"body":"返却期限を過ぎています"}`, got.body)
		})
	}
}
```

時間切れ、切断、接続できない場合も、同じ形で試す。相手が本当にこの形で答えるかは、このテストでは分からない。相手の試験環境で確かめるか、未確認として報告する。
