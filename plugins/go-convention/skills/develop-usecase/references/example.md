# 例：図書館の貸出の usecase

図書館の貸出の usecase とテストの組み立てを示す。名前、指定、上限の値は対象の資料から取る。`loanvo` は貸出の `domain/vo` の別名である。

## command：本を借りる

```go
// borrowTxOptions は、業務制約「貸出上限」を守る。FindBorrower が利用者の行をロックしてから数えるので、
// 同じ利用者への貸出は一件ずつ進む。待った後に最新の件数を読むため、READ COMMITTED にする。
var borrowTxOptions = tx.Options{Isolation: tx.ReadCommitted, RetryOn: tx.NoRetry, MaxRetries: 0}

// BorrowBook は、利用者が本を借りる。
type BorrowBook struct {
	tx       tx.Manager
	loans    domain.LoanRepository
	ids      idgen.Generator
	calendar loanvo.LibraryCalendar
}

// LoanRequest は、利用者が出す貸出の申し込みである。
type LoanRequest struct {
	User   vo.UserID
	Book   vo.BookID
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

本を返す command は、`FindLoan` で sum type の `Loan` を得て `Return` を呼び、`ApplyReturned` に渡すだけで、返却済みかどうかを調べない。拒むのは返却済みの型の `Return` である。

## query：借りている本を見る

```go
// myLoansTxOptions は、冊数と一覧の二つの SQL を同じ時点で答えさせるため、REPEATABLE READ にする。
var myLoansTxOptions = tx.Options{Isolation: tx.RepeatableRead, RetryOn: tx.NoRetry, MaxRetries: 0}

// MyLoansReader は、利用者の貸出を読むポートである。
type MyLoansReader interface {
	CountActive(ctx context.Context, user vo.UserID) (int, error)
	ListDueSoonest(ctx context.Context, user vo.UserID) ([]DueLoan, error)
}

// ViewMyLoans は、いま借りている冊数と、返却期限の近い本を返す。
type ViewMyLoans struct {
	tx    tx.ReadManager
	loans MyLoansReader
}

func (u *ViewMyLoans) Execute(ctx context.Context, user vo.UserID) (MyLoans, error) {
	var view MyLoans
	err := u.tx.Read(ctx, myLoansTxOptions, func(ctx context.Context) error {
		count, err := u.loans.CountActive(ctx, user)
		if err != nil {
			return err
		}
		due, err := u.loans.ListDueSoonest(ctx, user)
		if err != nil {
			return err
		}
		view = MyLoans{ActiveCount: count, DueSoonest: due}
		return nil
	})
	if err != nil {
		return MyLoans{}, err
	}
	return view, nil
}
```

## 手順：延滞の通知の発行

`Claim` は回収と送信済みの記録を照合して再処理可能な要求だけを回収し、成否不明の要求は保留する。送信先は同じ冪等キーでの重複を防ぐ。

`Claim` は別の中継が同じ要求を先に回収した場合だけ `ErrNoticeAlreadyClaimed` を返す。巡回はその候補を飛ばす。送信先が対象の通知だけを拒否した `ErrNoticeDestinationRejected` でも続行する。拒否が続く場合の調査用に WARN で個別に記録し、巡回の処理 ID を付ける。

```go
var ErrNoticeAlreadyClaimed = errors.Define(errors.ErrConflict, "別の中継が通知を回収した")

// PublishOverdueNotices は、延滞の通知の要求を一件ずつ回収し、送り、記録する。
type PublishOverdueNotices struct {
	tx        tx.Manager
	requests  OverdueNoticeRequests // 手順が所有するポート
	publisher NoticePublisher       // 手順が所有する、外部へ送るポート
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
clk := fixedClock{now: now}
ids := fixedIDGenerator{id: loanID}

loans := repository.NewLoanRepository(clk)
sut := command.NewBorrowBook(tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler)), loans, ids, calendar)
```

## テストで観測する結果

| 対象 | 確かめること |
|---|---|
| 流れと保存 | 代表の一件で、`Find` とコマンドを通り、結果が保存される |
| コミットの範囲 | 一緒に確定する書き込みがすべて残る。途中の書き込みが失敗したら、先の書き込みも残らない。失敗は、実物の制約違反などで起こす |
| 複数の集約の事実で決まる可否 | ドメインが断ったら何も保存しないこと。読んだ事実がコミットまでに変わる場合 |
| query の時点 | 複数の SQL を使うなら、読み取りのポートを包み、SQL の間に別のコミットを挟んでも、同じ時点の答えになる |
| 拒否 | 代表の一つで、業務の変更が残らず、具体エラーが返る。拒否も再送に返す仕様なら、処理済みの記録と再送の結果も見る |
| 時刻と ID | 入力の時刻と、発行した ID が、出力と保存に使われる |
| 過負荷の制限 | 上限に達していると `Run` が始まらず、具体エラーが返る |
| 依存から外した相手 | 相手が停止していても、決めた結果が返る |
| 直すための操作 | 二度呼んでも結果が同じで、限った対象の外を拒む |
| 手順の途中の失敗 | それより前にコミットした変更が残る。一件に閉じた失敗では次へ進み、全体に及ぶ失敗では残りを試さない。失敗後の要求の状態が処理契約どおりになる |
| 手順の送信 | 送信ポートの mock が呼ばれた時点で、その件の回収がコミットされていて、冪等キーが渡る |

同時実行とリトライは、永続化が担うなら永続化のテストで確かめる。同じ実 DB を共有するので、直列で走らせる。
