// Package builders は、貸出中か返却済みの蔵書を、本番の書き込み経路で作る。
package builders

import (
	"context"
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/testsqlcgen"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// Member は、登録した利用者を作る。登録は貸出と別の業務で、この見本に書き込み経路が無い。
func Member(ctx context.Context, t *testing.T, db integrationtest.Database, id sharedvo.MemberID) {
	t.Helper()
	_, err := db.Reader.Exec(ctx, "INSERT INTO member VALUES ($1) ON CONFLICT DO NOTHING", id.Value().String())
	require.NoError(t, err)
}

// Title は、このパッケージが作る蔵書の題名である。
const Title = "蔵書の題名"

// Item は、空きの蔵書を作る。受け入れは貸出と別の業務で、この見本に書き込み経路が無い。
func Item(ctx context.Context, t *testing.T, db integrationtest.Database, id sharedvo.ItemID) {
	t.Helper()
	_, err := db.Reader.Exec(ctx, "INSERT INTO item VALUES ($1, $2) ON CONFLICT DO NOTHING", id.Value().String(), Title)
	require.NoError(t, err)
}

// CurrentLoan は、蔵書の今の貸出を読む。貸出中でなければ失敗する。
func CurrentLoan(ctx context.Context, t *testing.T, db integrationtest.Database, id sharedvo.ItemID) vo.LoanID {
	t.Helper()
	var loan string
	require.NoError(t, db.Reader.QueryRow(ctx, "SELECT loan_id FROM loan WHERE item_id = $1 AND status = 'on_loan'", id.Value().String()).Scan(&loan))
	return vo.NewLoanIDFromUUID(uuid.MustParse(loan))
}

// RequireConsistent は、貸出の表に食い違いが無いことを確かめる。
func RequireConsistent(ctx context.Context, t *testing.T, db integrationtest.Database) {
	t.Helper()
	mismatches, err := testsqlcgen.New(db.Reader).ListMismatchesForTest(ctx)
	require.NoError(t, err)
	require.Empty(t, mismatches)
}

// LentItemBuilder は、利用者が借りた蔵書を作る。
type LentItemBuilder struct {
	item       sharedvo.ItemID
	member     sharedvo.MemberID
	at         time.Time
	returnedAt time.Time
}

func NewLentItemBuilder(member sharedvo.MemberID) LentItemBuilder {
	return LentItemBuilder{
		item:   sharedvo.NewItemIDFromUUID(uuid.New()),
		member: member, at: time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC), returnedAt: time.Date(2026, 10, 8, 1, 0, 0, 0, time.UTC),
	}
}

func (b LentItemBuilder) WithItem(id sharedvo.ItemID) LentItemBuilder {
	b.item = id
	return b
}

func (b LentItemBuilder) WithLentAt(at time.Time) LentItemBuilder {
	b.at = at
	return b
}

func (b LentItemBuilder) WithReturnedAt(at time.Time) LentItemBuilder {
	b.returnedAt = at
	return b
}

// Build は、貸出中の蔵書を作る。
func (b LentItemBuilder) Build(ctx context.Context, t *testing.T, db integrationtest.Database) {
	t.Helper()
	Member(ctx, t, db, b.member)
	Item(ctx, t, db, b.item)
	b.change(ctx, t, db, func(ctx context.Context, items *repository.ItemRepository, item item.Item) error {
		lent, err := item.Lend(event.NewItemBorrowedEvent(b.item, b.member, vo.NewLentAt(b.at)))
		if err != nil {
			return err
		}
		return items.ApplyLent(ctx, lent)
	})
}

// BuildReturned は、借りて返した蔵書を作る。
func (b LentItemBuilder) BuildReturned(ctx context.Context, t *testing.T, db integrationtest.Database) {
	t.Helper()
	b.Build(ctx, t, db)
	loan := CurrentLoan(ctx, t, db, b.item)
	b.change(ctx, t, db, func(ctx context.Context, items *repository.ItemRepository, item item.Item) error {
		returned, err := item.Return(loan, vo.NewReturnedAt(b.returnedAt))
		if err != nil {
			return err
		}
		return items.ApplyReturned(ctx, returned)
	})
}

func (b LentItemBuilder) change(ctx context.Context, t *testing.T, db integrationtest.Database, apply func(context.Context, *repository.ItemRepository, item.Item) error) {
	t.Helper()
	items := repository.NewItemRepository(idgen.NewV7())
	manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))
	_, err := manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
		item, err := items.FindByID(ctx, b.item)
		if err != nil {
			return struct{}{}, err
		}
		return struct{}{}, apply(ctx, items, item)
	})
	require.NoError(t, err)
}
