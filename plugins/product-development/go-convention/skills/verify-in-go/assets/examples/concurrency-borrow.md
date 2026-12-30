# 貸出ユースケースの Run に割り込む

[usecase の実装](../../../implement-in-go/SKILL.md#頼まれた仕事の入口)の貸出の例の `command_test` に置く。[テスト用の DB](../../references/database-tests.md)の準備と[同期の部品](concurrency-tools.md)を使う。二つの貸出操作が読み取りを終えたら、一方を再開し、そのコミットを待ってから、もう一方を再開する。実物のリポジトリを包むのは、同期点を置く読み取りだけである。

このテストが示すことは、先手だけが成立し、後手の具体エラーと貸出履歴のロールバックが整合することである。未コミットの一意キーで待つ場合はリポジトリの例で扱う。

```go
package command_test

import (
	"context"
	"fmt"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	"example.com/library/api/internal/lending/loan/domain"
	loanvo "example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/repository"
	"example.com/library/api/internal/lending/loan/usecase/command"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	"example.com/library/internal/shared/vo"
)

type borrowClock struct{ now time.Time }

func (c borrowClock) Now() time.Time { return c.now }

type fixedLoanID struct{ id uuid.UUID }

func (f fixedLoanID) NewID() uuid.UUID { return f.id }

func newLoanUser(t *testing.T, ctx context.Context) vo.UserID {
	t.Helper()
	id := vo.NewUserIDFromUUID(uuid.New())
	// 利用者は貸出と別の業務が所有する。この例ではその書き込み経路が無い。
	_, err := suite.Database.Client().Exec(ctx, "INSERT INTO users (user_id) VALUES ($1)", id.String())
	require.NoError(t, err)
	return id
}

type pausedBorrow struct {
	domain.LoanRepository
	afterRead *integrationtest.Turn
}

func (r pausedBorrow) FindBorrower(ctx context.Context, user vo.UserID, book vo.BookID) (domain.Borrower, error) {
	borrower, err := r.LoanRepository.FindBorrower(ctx, user, book)
	if err != nil {
		return domain.Borrower{}, err
	}
	return borrower, r.afterRead.Pause(ctx)
}

func TestBorrowBookRejectsConcurrentDuplicate(t *testing.T) {
	for _, first := range []string{"A", "B"} {
		t.Run(first+"が先にコミットする", func(t *testing.T) {
			now := time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)
			pool := suite.Database.Client()
			require.GreaterOrEqual(t, pool.Config().MaxConns, int32(3))
			manager := tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler))
			repo := repository.NewLoanRepository(borrowClock{now})
			ctx, s := integrationtest.NewScenario(t)
			observer, err := suite.Reader.Acquire(ctx)
			require.NoError(t, err)
			t.Cleanup(observer.Release)
			book := vo.NewBookIDFromUUID(uuid.New())
			req := [2]command.LoanRequest{
				{User: newLoanUser(t, ctx), Book: book, LentAt: loanvo.NewLentAt(now)},
				{User: newLoanUser(t, ctx), Book: book, LentAt: loanvo.NewLentAt(now)},
			}
			ids := [2]fixedLoanID{{uuid.New()}, {uuid.New()}}
			gates := [2]*integrationtest.Turn{integrationtest.NewTurn(), integrationtest.NewTurn()}
			var workers [2]<-chan integrationtest.Reply[command.LoanReceipt]
			for i := range workers {
				borrow := command.NewBorrowBook(manager, pausedBorrow{repo, gates[i]}, ids[i], loanvo.NewLibraryCalendar(14))
				workers[i] = integrationtest.Launch(ctx, s, func(ctx context.Context) (command.LoanReceipt, error) {
					return borrow.Execute(ctx, req[i])
				})
			}
			for i, gate := range gates {
				integrationtest.Receive(t, ctx, fmt.Sprintf("操作 %d の読み取り", i), gate.Arrived)
			}
			winner := 0
			if first == "B" {
				winner = 1
			}
			loser := 1 - winner

			close(gates[winner].Proceed)
			accepted := integrationtest.Receive(t, ctx, "先行の応答", workers[winner])
			require.NoError(t, accepted.Err)
			require.Equal(t, ids[winner].id, accepted.Value.Loan.Value())
			close(gates[loser].Proceed)
			rejected := integrationtest.Receive(t, ctx, "競合した操作の応答", workers[loser])
			require.ErrorIs(t, rejected.Err, domain.ErrBookOnLoan)
			require.Zero(t, rejected.Value)

			var committed, active int
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM loan WHERE book_id=$1", book.String()).Scan(&committed))
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM active_loan WHERE book_id=$1 AND user_id=$2", book.String(), req[winner].User.String()).Scan(&active))
			require.Equal(t, 1, committed, "拒否された貸出の履歴もロールバックする")
			require.Equal(t, 1, active)
		})
	}
}
```
