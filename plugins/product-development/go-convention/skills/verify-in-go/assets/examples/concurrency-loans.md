# 貸出の競合を PostgreSQL で確かめる

[リポジトリの実装](../../../implement-in-go/SKILL.md#頼まれた仕事の入口)の貸出の例に合わせ、このテストコードは `repository_test` パッケージに置く。DB は[テスト用の DB](../../references/database-tests.md)の手順で準備し、貸出のマイグレーションと本番コードの `LoanRepository` 実装を使う。`Turn` と `WaitBlocked` を含む[同期の部品](concurrency-tools.md)もテストコードと一緒に用意する。`suite.Reader` はロック待ちとコミット後の行を確認するための PostgreSQL への接続プール、`fixedClock` は [usecase の実装](../../../implement-in-go/SKILL.md#頼まれた仕事の入口)の貸出の例の固定時計である。

| テスト | このテストが示すこと | 示さないこと |
|---|---|---|
| `TestLoanRepositoryFindBorrowerWaitsForCommittedCount` | 後続トランザクションは、先行トランザクションが取得した `users` の行ロックが解放されるまで待ち、コミット後の貸出冊数で上限を判定する。A と B のどちらが先行する場合も試す | 他の分離レベルでの挙動や、同じ利用者の行をロックしない書き込みと競合した場合の挙動 |
| `TestLoanRepositoryApplyLentWaitsForUniqueConstraint` | 同じ本の行を `active_loan` に挿入しようとする後続トランザクションは、先行トランザクションのコミットを待つ。その後、後続の `ApplyLent` は一意制約違反を `domain.ErrBookOnLoan` として返す | ユースケース全体のコミット範囲 |
| `TestLoanRepositoryApplyReturnedRejectsStaleVersion` | 返却処理が貸出を読んだ後に別の処理が `version` を更新すると、`ApplyReturned` は `repository.ErrLoanVersionConflict` を返し、`loan_return` に行を追加しない | 競合相手が行う更新を業務上許可できるか |

```go
package repository_test

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"

	"example.com/library/api/internal/lending/loan/domain"
	loanvo "example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/repository"
	"example.com/library/api/internal/lending/loan/repository/builders"
	"example.com/library/api/internal/lending/loan/usecase/command"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	"example.com/library/internal/shared/vo"
)

type pausedLoanReads struct {
	domain.LoanRepository
	afterRead *integrationtest.Turn
}

func (r pausedLoanReads) FindBorrower(ctx context.Context, user vo.UserID, book vo.BookID) (domain.Borrower, error) {
	borrower, err := r.LoanRepository.FindBorrower(ctx, user, book)
	if err != nil {
		return domain.Borrower{}, err
	}
	return borrower, r.afterRead.Pause(ctx)
}

func loanFixture(t *testing.T) (*tx.Manager, *repository.LoanRepository, time.Time) {
	t.Helper()
	now := time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)
	pool := suite.Database.Client() // 二つの操作用と観測用の接続を確保する
	require.GreaterOrEqual(t, pool.Config().MaxConns, int32(3))
	return tx.NewPostgresManager(pool, slog.New(slog.DiscardHandler)), repository.NewLoanRepository(fixedClock{now: now}), now
}

func newLoanUser(t *testing.T, ctx context.Context) vo.UserID {
	t.Helper()
	id := vo.NewUserIDFromUUID(uuid.New())
	// 利用者は貸出と別の業務が所有する。この例ではその書き込み経路が無い。
	_, err := suite.Database.Client().Exec(ctx, "INSERT INTO users (user_id) VALUES ($1)", id.String())
	require.NoError(t, err)
	return id
}

func newLoanRequest(user vo.UserID, at time.Time) command.LoanRequest {
	return command.LoanRequest{User: user, Book: vo.NewBookIDFromUUID(uuid.New()), LentAt: loanvo.NewLentAt(at)}
}

func countLoans(t *testing.T, ctx context.Context, observer *pgxpool.Conn, user vo.UserID) int {
	t.Helper()
	var n int
	require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM active_loan WHERE user_id=$1", user.String()).Scan(&n))
	return n
}

func TestLoanRepositoryFindBorrowerWaitsForCommittedCount(t *testing.T) {
	// 貸出 DB を共有する。各ケースの ID は作り直す。
	for _, first := range []string{"A", "B"} {
		t.Run(first+"が先に利用者をロックする", func(t *testing.T) {
			manager, repo, now := loanFixture(t)
			ctx, s := integrationtest.NewScenario(t)
			observer, err := suite.Reader.Acquire(ctx)
			require.NoError(t, err)
			t.Cleanup(observer.Release)
			user := newLoanUser(t, ctx)
			for range 4 {
				builders.NewLoanBuilder().WithUser(user).WithID(loanvo.NewLoanIDFromUUID(uuid.New())).
					WithBook(vo.NewBookIDFromUUID(uuid.New())).WithLentAt(now).Build(ctx, t)
			}
			var requests [2]command.LoanRequest
			for i := range requests {
				requests[i] = newLoanRequest(user, now)
			}
			winner := 0
			if first == "B" {
				winner = 1
			}
			loser := 1 - winner
			pids := [2]chan int32{make(chan int32, 1), make(chan int32, 1)}
			held := integrationtest.NewTurn()
			apply := func(i int, port domain.LoanRepository) <-chan integrationtest.Reply[loanvo.LoanID] {
				id := loanvo.NewLoanIDFromUUID(uuid.New())
				return integrationtest.Launch(ctx, s, func(ctx context.Context) (loanvo.LoanID, error) {
					return manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (loanvo.LoanID, error) {
						pid, err := integrationtest.BackendPID(ctx)
						if err != nil {
							return loanvo.LoanID{}, err
						}
						select {
						case pids[i] <- pid:
						default: // 初回の接続だけを観測する
						}
						req := requests[i]
						b, err := port.FindBorrower(ctx, req.User, req.Book)
						if err != nil {
							return loanvo.LoanID{}, err
						}
						res, err := b.Borrow(id, req.LentAt, loanvo.NewLibraryCalendar(14))
						if err != nil {
							return loanvo.LoanID{}, err
						}
						return id, port.ApplyLent(ctx, res.Event)
					})
				})
			}

			a := apply(winner, pausedLoanReads{repo, held})
			integrationtest.Receive(t, ctx, "先行の読み取り", held.Arrived)
			b := apply(loser, repo)
			integrationtest.WaitBlocked(t, ctx, observer, integrationtest.Receive(t, ctx, "待つ側の PID", pids[loser]), integrationtest.Receive(t, ctx, "持つ側の PID", pids[winner]), b)
			close(held.Proceed)

			accepted := integrationtest.Receive(t, ctx, "先行のコミット", a)
			require.NoError(t, accepted.Err)
			rejected := integrationtest.Receive(t, ctx, "後続の応答", b)
			require.ErrorIs(t, rejected.Err, domain.ErrLoanLimit)
			require.Zero(t, rejected.Value)
			require.Equal(t, 5, countLoans(t, ctx, observer, user))
			var saved string
			require.NoError(t, observer.QueryRow(ctx, "SELECT loan_id::text FROM active_loan WHERE book_id=$1", requests[winner].Book.String()).Scan(&saved))
			require.Equal(t, accepted.Value.Value().String(), saved)
		})
	}
}

func TestLoanRepositoryApplyReturnedRejectsStaleVersion(t *testing.T) {
	manager, repo, now := loanFixture(t)
	ctx, s := integrationtest.NewScenario(t)
	observer, err := suite.Reader.Acquire(ctx)
	require.NoError(t, err)
	t.Cleanup(observer.Release)
	user := newLoanUser(t, ctx)
	book := vo.NewBookIDFromUUID(uuid.New())
	id := loanvo.NewLoanIDFromUUID(uuid.New())
	builders.NewLoanBuilder().WithUser(user).WithBook(book).WithID(id).WithLentAt(now).Build(ctx, t)
	const newVersion = 2

	stale := integrationtest.NewTurn()
	reader := integrationtest.Launch(ctx, s, func(ctx context.Context) (struct{}, error) {
		return manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
			loan, err := repo.FindLoan(ctx, id)
			if err != nil {
				return struct{}{}, err
			}
			result, err := loan.Return()
			if err != nil {
				return struct{}{}, err
			}
			if err := stale.Pause(ctx); err != nil {
				return struct{}{}, err
			}
			return struct{}{}, repo.ApplyReturned(ctx, result.Event)
		})
	})
	integrationtest.Receive(t, ctx, "更新前の version を読んだ", stale.Arrived)
	// 延滞操作の実装はこの例の外にある。競合相手がコミットする version の更新をここで実行する。
	tag, err := observer.Exec(ctx, "UPDATE active_loan SET version=$2 WHERE loan_id=$1", id.Value().String(), newVersion)
	require.NoError(t, err)
	require.EqualValues(t, 1, tag.RowsAffected())
	close(stale.Proceed)

	rejected := integrationtest.Receive(t, ctx, "古い version を保存した応答", reader)
	require.ErrorIs(t, rejected.Err, repository.ErrLoanVersionConflict)
	var version, returns int
	require.NoError(t, observer.QueryRow(ctx, "SELECT version FROM active_loan WHERE loan_id=$1", id.Value().String()).Scan(&version))
	require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM loan_return WHERE loan_id=$1", id.Value().String()).Scan(&returns))
	require.Equal(t, newVersion, version)
	require.Zero(t, returns)
}

func TestLoanRepositoryApplyLentWaitsForUniqueConstraint(t *testing.T) {
	for _, first := range []string{"A", "B"} {
		t.Run(first+"が先に同じ本を保存する", func(t *testing.T) {
			manager, repo, now := loanFixture(t)
			ctx, s := integrationtest.NewScenario(t)
			observer, err := suite.Reader.Acquire(ctx)
			require.NoError(t, err)
			t.Cleanup(observer.Release)
			book := vo.NewBookIDFromUUID(uuid.New())
			users := [2]vo.UserID{newLoanUser(t, ctx), newLoanUser(t, ctx)}
			ids := [2]loanvo.LoanID{loanvo.NewLoanIDFromUUID(uuid.New()), loanvo.NewLoanIDFromUUID(uuid.New())}
			pids := [2]chan int32{make(chan int32, 1), make(chan int32, 1)}
			winner := 0
			if first == "B" {
				winner = 1
			}
			loser := 1 - winner
			beforeCommit := integrationtest.NewTurn()
			write := func(i int) <-chan integrationtest.Reply[struct{}] {
				return integrationtest.Launch(ctx, s, func(ctx context.Context) (struct{}, error) {
					return manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
						pid, err := integrationtest.BackendPID(ctx)
						if err != nil {
							return struct{}{}, err
						}
						select {
						case pids[i] <- pid:
						default:
						}
						borrower, err := repo.FindBorrower(ctx, users[i], book)
						if err != nil {
							return struct{}{}, err
						}
						result, err := borrower.Borrow(ids[i], loanvo.NewLentAt(now), loanvo.NewLibraryCalendar(14))
						if err != nil {
							return struct{}{}, err
						}
						if err := repo.ApplyLent(ctx, result.Event); err != nil {
							return struct{}{}, err
						}
						if i == winner {
							return struct{}{}, beforeCommit.Pause(ctx)
						}
						return struct{}{}, nil
					})
				})
			}

			accepted := write(winner)
			integrationtest.Receive(t, ctx, "先手が一意キーを書いた", beforeCommit.Arrived)
			rejected := write(loser)
			integrationtest.WaitBlocked(t, ctx, observer, integrationtest.Receive(t, ctx, "待つ側の PID", pids[loser]),
				integrationtest.Receive(t, ctx, "一意キーを書いた側の PID", pids[winner]), rejected)
			close(beforeCommit.Proceed)

			require.NoError(t, integrationtest.Receive(t, ctx, "先手のコミット", accepted).Err)
			failed := integrationtest.Receive(t, ctx, "一意制約での拒否", rejected)
			require.ErrorIs(t, failed.Err, domain.ErrBookOnLoan)
			var owner string
			require.NoError(t, observer.QueryRow(ctx, "SELECT loan_id::text FROM active_loan WHERE book_id=$1", book.String()).Scan(&owner))
			require.Equal(t, ids[winner].Value().String(), owner)
			var count int
			require.NoError(t, observer.QueryRow(ctx, "SELECT count(*) FROM loan WHERE book_id=$1", book.String()).Scan(&count))
			require.Equal(t, 1, count)
		})
	}
}
```
