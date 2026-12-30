// Package builders は、保存済みの貸出を、本番の書き込み経路で作る。
package builders

import (
	"context"
	"log/slog"
	"testing"
	"uuid"

	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"

	loanvo "example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/repository"
	"example.com/library/api/internal/lending/loan/usecase/command"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/tx"
	"example.com/library/internal/shared/vo"
)

// Pool は、TestMain が一度だけ設定する。
var Pool *pgxpool.Pool

type LoanBuilder struct {
	id   uuid.UUID
	user uuid.UUID
	book uuid.UUID
	at   time.Time
}

type fixedID struct{ id uuid.UUID }

func (f fixedID) NewID() uuid.UUID { return f.id }

func NewLoanBuilder() LoanBuilder { return LoanBuilder{} }

func (b LoanBuilder) WithID(id loanvo.LoanID) LoanBuilder {
	return LoanBuilder{id: id.Value(), user: b.user, book: b.book, at: b.at}
}

func (b LoanBuilder) WithUser(user vo.UserID) LoanBuilder {
	return LoanBuilder{id: b.id, user: user.Value(), book: b.book, at: b.at}
}

func (b LoanBuilder) WithBook(book vo.BookID) LoanBuilder {
	return LoanBuilder{id: b.id, user: b.user, book: book.Value(), at: b.at}
}

func (b LoanBuilder) WithLentAt(at time.Time) LoanBuilder {
	return LoanBuilder{id: b.id, user: b.user, book: b.book, at: at}
}

func (b LoanBuilder) Build(ctx context.Context, t *testing.T) {
	t.Helper()
	_, err := Pool.Exec(ctx, "INSERT INTO users VALUES ($1) ON CONFLICT DO NOTHING", b.user.String())
	require.NoError(t, err)
	manager := tx.NewPostgresManager(Pool, slog.New(slog.DiscardHandler))
	borrow := command.NewBorrowBook(manager, repository.NewLoanRepository(clock.NewSystem()), fixedID{b.id}, loanvo.NewLibraryCalendar(14))
	_, err = borrow.Execute(ctx, command.LoanRequest{User: vo.NewUserIDFromUUID(b.user), Book: vo.NewBookIDFromUUID(b.book), LentAt: loanvo.NewLentAt(b.at)})
	require.NoError(t, err)
}
