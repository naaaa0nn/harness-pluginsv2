package orchestration_test

import (
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/repository/builders"
	"example.com/library/internal/contexts/lending/testsqlcgen"
	itemcommand "example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/integrationtest"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// trace は、操作列に現れない蔵書を利用者ごとに何冊借りているかと、操作の列である。
type trace struct {
	Source string         `json:"source"`
	Start  map[string]int `json:"start"`
	Steps  []step         `json:"steps"`
}

// step は、操作一つ（借りる borrow、返す return、日を進める advance）と、その答えと、操作の後に貸出中の蔵書である。testdata/traces.json の一手と同じ形にする。
type step struct {
	Op       string            `json:"op"`
	Member   string            `json:"member,omitempty"`
	Item     string            `json:"item,omitempty"`
	Loan     int               `json:"loan,omitempty"` // 返す時に指す、何番目に成立した貸出か
	Days     int               `json:"days,omitempty"`
	Accepted bool              `json:"accepted"`
	Reason   string            `json:"reason,omitempty"`
	Held     map[string]string `json:"held"`
}

// movingClock は、操作の間に進められる時計である。
type movingClock struct{ now time.Time }

func (c *movingClock) Now() time.Time { return c.now }

// counter は、実物の DB につないだ貸出機である。操作列の利用者と蔵書の名前を、作るたびに新しい ID に対応させる。
type counter struct {
	db       integrationtest.Database
	borrow   *orchestration.BorrowItemUsecase
	giveBack *itemcommand.ReturnItemUsecase
	members  map[string]sharedvo.MemberID
	items    map[string]sharedvo.ItemID
	loans    []vo.LoanID // 成立した順
	clock    *movingClock
}

// newCounter は、利用者を登録し、それぞれが start の冊数を借りている状態から始める。
func newCounter(t *testing.T, db integrationtest.Database, start map[string]int) *counter {
	t.Helper()
	clock := &movingClock{time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)}
	manager := tx.NewPostgresManager(db.Client(), slog.New(slog.DiscardHandler))
	items := repository.NewItemRepository(idgen.NewV7())
	c := &counter{
		db:       db,
		borrow:   orchestration.NewBorrowItemUsecase(manager, repository.NewBorrowerRepository(), items, clock),
		giveBack: itemcommand.NewReturnItemUsecase(manager, items, clock),
		members:  map[string]sharedvo.MemberID{}, items: map[string]sharedvo.ItemID{}, clock: clock,
	}
	for name, lent := range start {
		c.members[name] = sharedvo.NewMemberIDFromUUID(uuid.New())
		builders.Member(t.Context(), t, db, c.members[name])
		for range lent {
			// 操作列の途中で延滞しないように、後の日に借りたことにする。
			builders.NewLentItemBuilder(c.members[name]).WithLentAt(clock.now.AddDate(0, 0, 30)).Build(t.Context(), t, db)
		}
	}
	return c
}

func (c *counter) item(t *testing.T, name string) sharedvo.ItemID {
	t.Helper()
	if _, ok := c.items[name]; !ok {
		c.items[name] = sharedvo.NewItemIDFromUUID(uuid.New())
		builders.Item(t.Context(), t, c.db, c.items[name])
	}
	return c.items[name]
}

// do は、操作を一つ行い、答えと、別の接続から読んだ貸出中の蔵書を返す。業務の拒否でない失敗では、テストを止める。
func (c *counter) do(t *testing.T, want step) step {
	t.Helper()
	var err error
	switch want.Op {
	case "borrow":
		err = c.borrow.Execute(t.Context(), orchestration.BorrowItemInput{Member: c.members[want.Member], Item: c.item(t, want.Item)})
		if err == nil {
			c.loans = append(c.loans, builders.CurrentLoan(t.Context(), t, c.db, c.item(t, want.Item)))
		}
	case "return":
		loan := vo.NewLoanIDFromUUID(uuid.New())
		if want.Loan > 0 {
			loan = c.loans[want.Loan-1]
		}
		err = c.giveBack.Execute(t.Context(), itemcommand.ReturnItemInput{Item: c.item(t, want.Item), Loan: loan})
	case "advance":
		c.clock.now = c.clock.now.AddDate(0, 0, want.Days)
	default:
		t.Fatalf("知らない操作 %q", want.Op)
	}
	done := step{Op: want.Op, Member: want.Member, Item: want.Item, Loan: want.Loan, Days: want.Days, Accepted: err == nil, Held: c.held(t)}
	if err != nil {
		reasons := errors.Reasons(err)
		require.Len(t, reasons, 1)
		require.Contains(t, []errors.Kind{errors.ErrPrecondition, errors.ErrConflict}, reasons[0].Kind(), "業務の拒否でない失敗: %v", err)
		done.Reason = reasons[0].Reason()
	}
	return done
}

// held は、この貸出機の蔵書のうち、貸出中のものと、借りている利用者を読む。
func (c *counter) held(t *testing.T) map[string]string {
	t.Helper()
	rows, err := testsqlcgen.New(c.db.Reader).ListLoansForTest(t.Context())
	require.NoError(t, err)
	open := map[string]string{}
	for _, row := range rows {
		if row.Status == "on_loan" {
			open[row.ItemID.String()] = row.MemberID.String()
		}
	}
	held := map[string]string{}
	for item, id := range c.items {
		for member, memberID := range c.members {
			if open[id.Value().String()] == memberID.Value().String() {
				held[item] = member
			}
		}
	}
	return held
}
