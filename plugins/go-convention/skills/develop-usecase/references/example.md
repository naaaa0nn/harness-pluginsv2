# 例：図書館の貸出の usecase

図書館の貸出の usecase とテストの組み立てを示す。名前、指定、上限の値は対象の資料から取る。`loanvo` は貸出の `domain/vo` の別名である。

## command：本を借りる

```go
// borrowTxOptions は、業務制約「貸出上限」を守る。数えた貸出が確定まで変わらないように SERIALIZABLE にし、直列化の失敗だけを最大3回やり直す。
var borrowTxOptions = tx.Options{Isolation: tx.Serializable, RetryOn: tx.SerializationFailure, MaxRetries: 3}

// BorrowBook は、利用者が本を借りる。
type BorrowBook struct {
	tx       tx.Manager
	loans    domain.LoanRepository
	ids      idgen.Generator
	calendar loanvo.LibraryCalendar
}

// LoanRequest は、利用者が出す貸出の申し込みである。
type LoanRequest struct {
	User   vo.UserNo
	Book   vo.BookNo
	LentAt loanvo.LentAt
}

// LoanReceipt は、利用者が受け取る貸出レシートである。
type LoanReceipt struct {
	Loan loanvo.LoanID
	Due  loanvo.Due
}

func (u *BorrowBook) Execute(ctx context.Context, req LoanRequest) (LoanReceipt, error) {
	loanID := loanvo.NewLoanIDFromUUID(u.ids.NewID()) // トランザクションの外で ID を発行する
	var receipt LoanReceipt
	err := u.tx.Run(ctx, borrowTxOptions, func(ctx context.Context) error {
		borrower, err := u.loans.FindBorrower(ctx, req.User, req.Book)
		if err != nil {
			return err
		}
		res, err := borrower.Borrow(loanID, req.LentAt, u.calendar)
		if err != nil {
			return err
		}
		if err := u.loans.ApplyLent(ctx, res.Event); err != nil {
			return err
		}
		receipt = LoanReceipt{Loan: res.Event.LoanID(), Due: res.Event.Due()}
		return nil
	})
	if err != nil {
		return LoanReceipt{}, err
	}
	return receipt, nil
}
```

本を返す command は、`FindLoan` で和型の `Loan` を得て `Return` を呼び、`ApplyReturned` に渡すだけで、返却済みかどうかを調べない。拒むのは返却済みの型の `Return` である。

## 手順：延滞の通知の発行

`Claim` は回収と送信済みの記録を照合して再処理可能な要求だけを回収し、成否不明の要求は保留する。送信先は同じ冪等キーでの重複を防ぐ。

`Claim` は別の中継が同じ要求を先に回収した場合だけ `ErrNoticeAlreadyClaimed` を返す。巡回はその候補を飛ばす。送信先が対象の通知だけを拒否した `ErrNoticeDestinationRejected` でも続行する。拒否が続く場合の調査用に WARN で個別に記録し、巡回の処理 ID を付ける。

```go
var ErrNoticeAlreadyClaimed = errors.Define(errors.ErrConflict, "別の中継が通知を回収した")

// PublishOverdueNotices は、延滞の通知の要求を一件ずつ回収し、送り、記録する。
type PublishOverdueNotices struct {
	tx        tx.Manager
	requests  OverdueNoticeRequests // 手順が所有する口
	publisher NoticePublisher       // 手順が所有する外部の副作用の口
	logger    *slog.Logger
	relay     contract.RelayID
	batch     contract.BatchSize
}

type SweepResult struct {
	Scope string
	ProcessedCount, FailedCount int
}

func (u *PublishOverdueNotices) Execute(ctx context.Context, operationID log.OperationID) (SweepResult, error) {
	result := SweepResult{Scope: "overdue_notices"}
	var candidates []contract.ClaimCandidate
	if err := u.tx.Run(ctx, claimTxOptions, func(ctx context.Context) error {
		var err error
		candidates, err = u.requests.ListClaimable(ctx, u.batch)
		return err
	}); err != nil {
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
		if !errors.Is(err, errors.ErrCommitOutcomeUnknown) {
			result.FailedCount++
		}
		if ctx.Err() != nil {
			return result, err
		}
		if !errors.Is(err, ErrNoticeDestinationRejected) {
			return result, err
		}
		attrs := append(log.ErrorAttrs(err),
			slog.String("actor_type", "scheduled_job"),
			slog.String("actor_id", "overdue_notices"),
			slog.String("operation", "notice.publish"),
			slog.String("operation_id", operationID.String()),
			slog.String("notice_request_id", c.RequestID().Value()),
			slog.String("outcome", "rejected"),
			slog.String("reason", "notice_destination_rejected"),
		)
		u.logger.LogAttrs(ctx, slog.LevelWarn, "この通知の送信が拒否されたため次へ進む", attrs...)
	}
	return result, nil
}

// publishOne は、回収と記録をそれぞれのトランザクションで確定させ、送るのはその間の外で行う。
func (u *PublishOverdueNotices) publishOne(ctx context.Context, c contract.ClaimCandidate) error {
	var claim contract.Claim
	if err := u.tx.Run(ctx, claimTxOptions, func(ctx context.Context) error {
		var err error
		claim, err = u.requests.Claim(ctx, u.relay, c)
		return err
	}); err != nil {
		return err
	}
	if err := u.publisher.Publish(ctx, claim.RequestID(), claim.Notice()); err != nil {
		return err
	}
	return u.tx.Run(ctx, recordTxOptions, func(ctx context.Context) error {
		return u.requests.RecordSucceeded(ctx, claim)
	})
}
```

## テストの組み立て

```go
type fixedClock struct{ now time.Time }

func (c fixedClock) Now() time.Time { return c.now }

type fixedIDGenerator struct{ id uuid.UUID }

func (g fixedIDGenerator) NewID() uuid.UUID { return g.id }
```

テストでは返す時刻と ID を指定して組み立てる。

```go
clk := fixedClock{now: returnedAt}
ids := fixedIDGenerator{id: eventID}

loans := repository.NewLoanRepository(clk, ids)
sut := command.NewReturnBook(tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler)), loans)
```

