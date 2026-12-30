# 例：本を借りる RPC

「本を借りる」RPC の入口とテストを示す。名前と方針は対象の proto と資料から取る。

## handler

```go
func (s *LoanServer) BorrowBook(ctx context.Context, req *connect.Request[loanv1.BorrowBookRequest]) (*connect.Response[loanv1.BorrowBookResponse], error) {
	actor, err := authorization.RequireActor(ctx) // 認可の interceptor が解決した主体
	if err != nil {
		return nil, err
	}
	// 返却期限を決める時刻は入口で一度だけ取る
	loanReq, err := dto.BorrowBookRequestToLoanRequest(req.Msg, actor.UserID(), loanvo.NewLentAt(s.clock.Now()))
	if err != nil {
		return nil, err
	}
	if op := log.OperationFromContext(ctx); op != nil {
		op.Target = slog.String("book_id", loanReq.Book.String())
	}
	receipt, err := s.borrowBook.Execute(ctx, loanReq)
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(dto.LoanReceiptToResponse(receipt)), nil
}

// policies は、手続きごとに求める主体である。表に無い手続きは拒む。
var policies = map[string]policy{
	loanv1connect.LoanServiceBorrowBookProcedure: requireRegisteredUser, // "/lending.v1.LoanService/BorrowBook"
	loanv1connect.LoanServiceReturnBookProcedure: requireRegisteredUser,
}

// CheckPolicies は、サービスの手続きがすべて policies にあるかを確かめる。組み立てが登録の前に呼び、失敗したら起動しない。
func CheckPolicies(service protoreflect.ServiceDescriptor) error {
	methods := service.Methods()
	for i := range methods.Len() {
		procedure := fmt.Sprintf("/%s/%s", service.FullName(), methods.Get(i).Name())
		if _, ok := policies[procedure]; !ok {
			return errors.With(ErrPolicyMissing, "operation", procedure)
		}
	}
	return nil
}
```

## dto

具象型ごとにフィールドが異なる結果は、`dto` の型 switch で応答に変換する。`query.Availability` は、本が借りられるかを表すリードモデルで、`Available` か `LentOut` である。

```go
package dto

func BorrowBookRequestToLoanRequest(msg *loanv1.BorrowBookRequest, user vo.UserID, lentAt loanvo.LentAt) (command.LoanRequest, error) {
	book, err := vo.ParseBookID(msg.GetBookId()) // 拒む時は、理由コードを持つ具体エラーを返す
	if err != nil {
		return command.LoanRequest{}, errors.InField(err, "book_id")
	}
	return command.LoanRequest{User: user, Book: book, LentAt: lentAt}, nil
}

func LoanReceiptToResponse(r command.LoanReceipt) *loanv1.BorrowBookResponse {
	return &loanv1.BorrowBookResponse{LoanId: r.Loan.String(), DueOn: r.Due.String()}
}

func AvailabilityToResponse(a query.Availability) (*loanv1.GetAvailabilityResponse, error) {
	switch a := a.(type) {
	case query.Available:
		return &loanv1.GetAvailabilityResponse{Available: true}, nil
	case query.LentOut:
		return &loanv1.GetAvailabilityResponse{DueOn: a.Due.String()}, nil
	default:
		return nil, ErrUnknownAvailability
	}
}
```

## 最も外の interceptor

記録、認証、認可の順に組む。外側が ctx に `log.Operation` を載せ、認証が得た主体を記録と認可に渡す。認証が失敗しても外側で記録する。

対象 ID は handler で検証した値から取得する。一件ごとに記録する手続きかは、手続きの表から引く。保護された情報を除く読み取りの成功は `countReadSuccess` に渡す。

境界に届いたエラーは `failure.Of` で一度だけ判定し、ログと応答の両方をその結果から作る。

```go
func OperationLogger(logger *slog.Logger, now func() time.Time, requestID func(context.Context) string, recordsEach func(string) bool, countReadSuccess func(string)) connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			started := now()
			op := log.Operation{
				ActorType: "unauthenticated",
				Name:      req.Spec().Procedure,
				RequestID: requestID(ctx),
			}
			ctx = log.WithOperation(ctx, &op)
			res, err := next(ctx, req)
			if err == nil {
				if op.Outcome == "" {
					op.Outcome = "success"
				}
				if recordsEach(op.Name) || op.Outcome != "success" {
					logger.LogAttrs(ctx, slog.LevelInfo, "RPCの結果を確認した", op.Attrs(now().Sub(started))...)
				} else {
					countReadSuccess(op.Name)
				}
				return res, nil
			}

			f := failure.Of(err)
			op.Outcome = f.Outcome()
			attrs := append(op.Attrs(now().Sub(started)), slog.String("code", f.Code().String()))
			logger.LogAttrs(ctx, f.Level(failure.Answered), "RPCを完了できなかった", append(attrs, f.Attrs()...)...)
			return nil, rpcerr.New(f)
		}
	}
}

func Authenticate(verify func(context.Context, http.Header) (authn.Subject, error)) connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			subject, err := verify(ctx, req.Header())
			if err != nil {
				return nil, err
			}
			if op := log.OperationFromContext(ctx); op != nil {
				op.ActorType, op.ActorID = "user", subject.InternalID()
			}
			return next(authn.WithSubject(ctx, subject), req)
		}
	}
}
```

`commonv1.Rejection` は、この API の proto で定めたメッセージである。呼び出し元は、Code でなく `Reason` で分岐する。

```go
package rpcerr

func New(f failure.Failure) *connect.Error {
	res := connect.NewError(f.Code(), fmt.Errorf("%s", f.Message()))
	for _, r := range f.Reasons() {
		detail, err := connect.NewErrorDetail(&commonv1.Rejection{Field: r.Field(), Reason: r.Reason()})
		if err != nil { // 固定の値を変換できないのは、実装の間違いである
			return connect.NewError(connect.CodeInternal, errors.ErrInternal)
		}
		res.AddDetail(detail)
	}
	return res
}
```

`defer` で panic を回収したら、同じ `op` を使い[ログの属性](../../write-logs/SKILL.md#3-外部の文言を信じずerrerror-を渡さない)に従って ERROR を一行記録し、「内部エラー」を返す。

## main と組み立て

```go
func main() {
	logger := log.New(os.Stdout, slog.LevelInfo)
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	err := run(ctx, logger)
	stopRequested := ctx.Err() != nil
	stop()
	os.Exit(process.Exit(ctx, logger, stopRequested, err)) // 一度だけ記録し、終了コードを返す
}

// run の中で、方針の漏れを確かめ、環境で変わるものだけを Deps に詰める。
if err := handler.CheckPolicies(loanv1.File_lending_v1_loan_proto.Services().ByName("LoanService")); err != nil {
	return err
}
mux := app.NewMux(app.Deps{
	Pool:          pool,
	ReadPool:      readPool,
	Logger:        logger,
	Clock:         clock.NewSystem(),
	IDs:           ids, // 対象に合わせて組み立てで選ぶ
	TokenVerifier: authn.NewVerifier(cfg.Issuer),
})
```

## API のテストの組み立て

```go
type fixedTokenVerifier struct {
	token   string
	subject authn.Subject
}

func (v fixedTokenVerifier) Verify(_ context.Context, header http.Header) (authn.Subject, error) {
	if header.Get("Authorization") == "Bearer "+v.token {
		return v.subject, nil
	}
	return authn.Subject{}, errors.ErrUnauthenticated
}
```

```go
verifier := fixedTokenVerifier{token: "token-user-a", subject: subjectUserA}

server := httptest.NewServer(app.NewMux(app.Deps{
	Pool:          suite.Database.Client(),
	ReadPool:      suite.Reader,
	Logger:        slog.New(slog.DiscardHandler),
	Clock:         clk,
	IDs:           ids,
	TokenVerifier: verifier,
}))
t.Cleanup(server.Close)
client := loanv1connect.NewLoanServiceClient(server.Client(), server.URL)
```

## テストで観測する結果

| 入口 | 確かめること |
|---|---|
| RPC の成功 | 応答の内容と、代表的な変更の反映 |
| RPC の拒否 | Code と文面と理由コード、項目の名前。具体エラーごとに別のケースにする。成否が不明なら、確かめ方が文面に載る。対応表そのものは `failure` のテストで一度だけ確かめ、RPC ごとに繰り返さない |
| 保護 | 方針の表に無い手続きがあると起動しない。主体が無い、許可されない主体、欠けた値、不正な入力 |
| 再送を受ける RPC | キーの欠落、同じ要求の再送、別の要求による同じキーの使用 |
| 受信 | 本番と同じ登録と変換を通す。反映と受け取りの確定、再処理できる失敗の再配信、再処理しない拒否の扱い、欠けた入力で業務の処理が呼ばれないこと |
| 巡回 | 一回分を実行する。一件の失敗なら次の候補が処理され、残りにも及ぶ失敗なら処理されない。ループを手順が持つなら、手順を呼ぶことだけを確かめる |

公開応答と保護を直接観測する BDD は、入口のテストが担う。

## HTTP と Connect v1 の読み取り上限

HTTP 本文と展開後のメッセージに別の上限を設ける。

Connect v1 の unary では、`WithReadMaxBytes` と mux を包む `http.MaxBytesHandler` のどちらの上限を超えても、interceptor の前に `ResourceExhausted` が返る。この応答は失敗の対応表を通らない。

未登録の手続きへの HTTP `404` は、Connect クライアントで `Unimplemented` になる。生成された `Unimplemented` ハンドラーも、呼び出されたメソッドから `Unimplemented` を返す。

```go
path, handler := loanv1connect.NewLoanServiceHandler(service,
	connect.WithReadMaxBytes(maxMessageBytes), connect.WithInterceptors(interceptors...))
mux.Handle(path, handler)

server := &http.Server{
	Handler:           http.MaxBytesHandler(mux, maxBodyBytes),
	ReadHeaderTimeout: headerTimeout,
	ReadTimeout:       requestReadTimeout,
	MaxHeaderBytes:    maxHeaderBytes,
}
```

HTTP 上限内でメッセージ上限を超えた本文が、認証と RPC の実装に届かないことを確かめる。

```go
func TestWithReadMaxBytes(t *testing.T) {
	const maxMessageBytes = 64
	t.Parallel()
	tests := []struct {
		id, name, description string
		payloadBytes          int
		wantCode              connect.Code
	}{
		{
			id:   "52fc2b",
			name: "上限を超えた未認証リクエスト",
			description: `Given: Connect のメッセージ上限が64バイトである
When: 64バイトの文字列を JSON にして認証情報なしで送る
Then: 認証と RPC の実装に届かず ResourceExhausted が返る`,
			payloadBytes: maxMessageBytes,
			wantCode:     connect.CodeResourceExhausted,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			authCalled := false
			auth := connect.UnaryInterceptorFunc(func(_ connect.UnaryFunc) connect.UnaryFunc {
				return func(context.Context, connect.AnyRequest) (connect.AnyResponse, error) {
					authCalled = true
					return nil, connect.NewError(connect.CodeUnauthenticated, fmt.Errorf("missing credentials"))
				}
			})
			handler := connect.NewUnaryHandler("/test.Service/Call",
				func(context.Context, *connect.Request[wrapperspb.StringValue]) (*connect.Response[wrapperspb.StringValue], error) {
					t.Error("拒否されたリクエストが RPC の実装に届いた")
					return nil, connect.NewError(connect.CodeInternal, nil)
				},
				connect.WithReadMaxBytes(maxMessageBytes), connect.WithInterceptors(auth),
			)
			body := strings.NewReader(`"` + strings.Repeat("x", tt.payloadBytes) + `"`)
			req := httptest.NewRequestWithContext(t.Context(), http.MethodPost, "/test.Service/Call", body)
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("Connect-Protocol-Version", "1")
			rec := httptest.NewRecorder()
			http.MaxBytesHandler(handler, 1024).ServeHTTP(rec, req)

			var response struct {
				Code string `json:"code"`
			}
			if err := json.Unmarshal(rec.Body.Bytes(), &response); err != nil {
				t.Fatal(err)
			}
			if response.Code != tt.wantCode.String() || authCalled {
				t.Fatal("本文の上限超過を認証前に拒否できなかった")
			}
		})
	}
}
```

## 操作ログのテスト

認証拒否、認証後の失敗、読み取りの成功、非同期処理を公開入口から試す。

```go
func TestOperationLogger(t *testing.T) {
	t.Parallel()
	const secret = "private-log-marker"
	const procedure = "/test.Service/Call"
	const userA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"
	const bookA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"
	operationID := log.OperationID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"))
	verifier := fixedTokenVerifier{token: secret, subject: authn.UserSubject(userA)}
	tests := []struct {
		id, name, description string
		token, actorType, actorID, bookID, outcome, reason, kind, sqlState string
		accepted, readOnly, unknown bool
		wantErr error
		code connect.Code
		level string
	}{
		{id: "e9f307", name: "認証拒否",
			description: `Given: トークンが無い
When: RPC を呼び出す
Then: 認証拒否を表すログを一行記録する`,
			actorType: "unauthenticated", outcome: "rejected",
			reason: "unauthenticated", kind: "unauthenticated", level: "INFO", code: connect.CodeUnauthenticated},
		{id: "1de382", name: "認証後の失敗",
			description: `Given: 内部 ID を確認できるトークンがある
When: RPC の実行中に外部エラーが起きる
Then: 主体と対象と結果をログに一行記録し、秘密値は含めない`,
			token: "Bearer " + secret, actorType: "user", actorID: userA,
			bookID: bookA, outcome: "failed", reason: "conflict", kind: "conflict", sqlState: "40001", level: "INFO", code: connect.CodeAborted},
		{id: "c1b982", name: "保存値の破損",
			description: `Given: 認証済みのリクエスト
When: 破損した保存値を読む
Then: failed を ERROR で記録する`,
			token: "Bearer " + secret, actorType: "user", actorID: userA, bookID: bookA,
			wantErr: errors.Stored(vo.ErrMalformedBookID, "restore_loan"),
			outcome: "failed", reason: "stored_value_invalid", kind: "internal", level: "ERROR", code: connect.CodeInternal},
		{id: "e106cd", name: "コミット結果が不明",
			description: `Given: 認証済みのリクエスト
When: コミットの成否を確認できない
Then: unknown を WARN で記録し、種類は切断のまま残る`,
			token: "Bearer " + secret, actorType: "user", actorID: userA, bookID: bookA,
			wantErr: errors.OutcomeUnknown(errors.ErrUnavailable), outcome: "unknown", unknown: true, reason: "unavailable",
			kind: "unavailable", level: "WARN", code: connect.CodeUnknown},
		{id: "383add", name: "業務の拒否",
			description: `Given: 認証済みのリクエスト
When: 貸出の条件を満たさない
Then: rejected を INFO で記録する`,
			token: "Bearer " + secret, actorType: "user", actorID: userA, bookID: bookA,
			wantErr: domain.ErrLoanLimit, outcome: "rejected", reason: "loan_limit",
			kind: "precondition", level: "INFO", code: connect.CodeFailedPrecondition},
		{id: "46acb9", name: "読み取りの成功",
			description: `Given: 大量の読み取りを扱う手続き
When: 読み取りに成功する
Then: 操作ごとのログは出ない`,
			token: "Bearer " + secret, readOnly: true},
		{id: "91c64e", name: "非同期処理の受付と完了",
			description: `Given: ワーカーが処理する操作
When: 受付が確定しワーカーが処理結果を記録する
Then: 受付と完了が同じ処理 ID で一行ずつ記録される`,
			token: "Bearer " + secret, accepted: true},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			var out bytes.Buffer
			logger := slog.New(slog.NewJSONHandler(&out, nil))
			now := func() time.Time { return time.Unix(0, 0) }
			readSuccesses := 0
			interceptor := handler.OperationLogger(logger, now, func(context.Context) string { return "req-7" },
				func(string) bool { return !tt.readOnly }, func(string) { readSuccesses++ })
			handler := connect.NewUnaryHandler(procedure,
				func(ctx context.Context, req *connect.Request[wrapperspb.StringValue]) (*connect.Response[wrapperspb.StringValue], error) {
					if req.Msg.GetValue() != bookA {
						return nil, errors.ErrInvalidInput
					}
					op := log.OperationFromContext(ctx)
					op.Target = slog.String("book_id", req.Msg.GetValue())
					if tt.readOnly || tt.accepted {
						if tt.accepted {
							op.Outcome, op.OperationID = "accepted", operationID
						}
						return connect.NewResponse(wrapperspb.String("ok")), nil
					}
					if tt.wantErr != nil {
						return nil, tt.wantErr
					}
					cause := &pgconn.PgError{Code: "40001", Message: secret, Detail: secret, Hint: secret}
					return nil, fmt.Errorf("%w: %w", errors.ErrConflict, cause)
				},
				connect.WithInterceptors(interceptor, handler.Authenticate(verifier.Verify)),
			)
			req := httptest.NewRequestWithContext(t.Context(), http.MethodPost, procedure, strings.NewReader(`"`+bookA+`"`))
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("Connect-Protocol-Version", "1")
			req.Header.Set("Authorization", tt.token)
			rec := httptest.NewRecorder()
			handler.ServeHTTP(rec, req)

			if tt.readOnly {
				if rec.Code != http.StatusOK || out.Len() != 0 || readSuccesses != 1 {
					t.Fatal("読み取りの成功を集計できなかったか、個別ログが出た")
				}
				return
			}
			if tt.accepted {
				done := log.Operation{Name: procedure, OperationID: operationID, Outcome: "partial_success",
					ActorType: "scheduled_job", ActorID: "loan_worker", RequestID: "worker-1"}
				logger.LogAttrs(t.Context(), slog.LevelInfo, "処理結果を確定した", done.Attrs(0)...)
				results := []string{"accepted", "partial_success"}
				if bytes.Count(out.Bytes(), []byte("\n")) != len(results) {
					t.Fatal("受付と完了が一行ずつ記録されていない")
				}
				for i, line := range bytes.Split(bytes.TrimSpace(out.Bytes()), []byte("\n")) {
					var entry map[string]any
					if err := json.Unmarshal(line, &entry); err != nil {
						t.Fatal(err)
					}
					if entry["operation_id"] != operationID.String() || entry["outcome"] != results[i] {
						t.Fatal("処理 ID または結果が一致しない")
					}
				}
				return
			}
			if strings.Contains(out.String(), secret) || bytes.Count(out.Bytes(), []byte("\n")) != 1 {
				t.Fatal("ログが一行でないか、秘密が含まれている")
			}
			var entry map[string]any
			if err := json.Unmarshal(out.Bytes(), &entry); err != nil {
				t.Fatal(err)
			}
			want := map[string]string{
				"actor_type": tt.actorType, "operation": procedure, "outcome": tt.outcome, "level": tt.level,
				"request_id": "req-7", "code": tt.code.String(), "actor_id": tt.actorID,
				"book_id": tt.bookID, "reason": tt.reason, "kind": tt.kind, "sqlstate": tt.sqlState,
			}
			if entry["duration_ms"] != float64(0) || entry["outcome_unknown"] != tt.unknown {
				t.Error("経過ミリ秒か成否不明が期待と異なる")
			}
			for key, value := range want {
				got, present := entry[key]
				if value == "" && present || value != "" && got != value {
					t.Errorf("%s の記録が期待と異なる", key)
				}
			}
		})
	}
}
```
