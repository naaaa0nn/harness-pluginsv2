package command_test

import (
	"log/slog"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/require"

	itemvo "example.com/library/api/internal/lending/item/domain/vo"
	itemrepository "example.com/library/api/internal/lending/item/repository"
	"example.com/library/api/internal/lending/item/repository/builders"
	"example.com/library/api/internal/lending/item/testsqlcgen"
	itemcommand "example.com/library/api/internal/lending/item/usecase/command"
	memberrepository "example.com/library/api/internal/lending/member/repository"
	"example.com/library/api/internal/lending/orchestration/usecase/command"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/tx"
	"example.com/library/internal/shared/vo"
)

// trace は、利用者ごとの開始時の冊数と、操作の列である。
type trace struct {
	Source string         `json:"source"`
	Start  map[string]int `json:"start"`
	Steps  []step         `json:"steps"`
}

// step は、操作一つと、その答えと、操作の後に貸出中の蔵書である。testdata/traces.json の一手と同じ形にする。
type step struct {
	Op       string            `json:"op"`
	Member   string            `json:"member,omitempty"`
	Item     string            `json:"item"`
	Accepted bool              `json:"accepted"`
	Reason   string            `json:"reason,omitempty"`
	Held     map[string]string `json:"held"`
}

// counter は、実物の DB につないだ貸出機である。操作列の利用者と蔵書の名前を、作るたびに新しい ID に対応させる。
type counter struct {
	borrow   *command.BorrowItemUsecase
	giveBack *itemcommand.ReturnItemUsecase
	members  map[string]vo.MemberID
	items    map[string]itemvo.ItemID
	now      time.Time
}

// newCounter は、利用者を登録し、それぞれが start の冊数を借りている状態から始める。
func newCounter(t *testing.T, start map[string]int) *counter {
	t.Helper()
	now := time.Date(2026, 10, 1, 1, 0, 0, 0, time.UTC)
	manager := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))
	items := itemrepository.NewItemRepository(fixedClock{now})
	c := &counter{
		borrow:   command.NewBorrowItemUsecase(manager, memberrepository.NewMemberRepository(), items, idgen.NewV7()),
		giveBack: itemcommand.NewReturnItemUsecase(manager, items),
		members:  map[string]vo.MemberID{}, items: map[string]itemvo.ItemID{}, now: now,
	}
	for name, lent := range start {
		c.members[name] = vo.NewMemberIDFromUUID(uuid.New())
		builders.Member(t.Context(), t, c.members[name])
		for range lent {
			builders.NewLentItemBuilder(c.members[name]).Build(t.Context(), t)
		}
	}
	return c
}

func (c *counter) item(t *testing.T, name string) itemvo.ItemID {
	t.Helper()
	if _, ok := c.items[name]; !ok {
		c.items[name] = itemvo.NewItemIDFromUUID(uuid.New())
		builders.Item(t.Context(), t, c.items[name])
	}
	return c.items[name]
}

// do は、操作を一つ行い、答えと、別の接続から読んだ貸出中の蔵書を返す。業務の拒否でない失敗では、テストを止める。
func (c *counter) do(t *testing.T, op, member, item string) step {
	t.Helper()
	var err error
	switch op {
	case "borrow":
		err = c.borrow.Execute(t.Context(), command.BorrowItemInput{Member: c.members[member], Item: c.item(t, item), LentAt: itemvo.NewLentAt(c.now)})
	case "return":
		err = c.giveBack.Execute(t.Context(), c.item(t, item))
	default:
		t.Fatalf("知らない操作 %q", op)
	}
	done := step{Op: op, Member: member, Item: item, Accepted: err == nil, Held: c.held(t)}
	if err != nil {
		reasons := errors.Reasons(err)
		require.Len(t, reasons, 1)
		require.Equal(t, errors.ErrPrecondition, reasons[0].Kind(), "業務の拒否でない失敗: %v", err)
		done.Reason = reasons[0].Reason()
	}
	return done
}

// held は、この貸出機の蔵書のうち、貸出中のものと、借りている利用者を読む。
func (c *counter) held(t *testing.T) map[string]string {
	t.Helper()
	rows, err := testsqlcgen.New(suite.Reader).ListActiveLoansForTest(t.Context())
	require.NoError(t, err)
	active := map[string]string{}
	for _, row := range rows {
		active[row.ItemID.String()] = row.MemberID.String()
	}
	held := map[string]string{}
	for item, id := range c.items {
		for member, memberID := range c.members {
			if active[id.String()] == memberID.String() {
				held[item] = member
			}
		}
	}
	return held
}

// counts は、貸した事実と返した事実から、いま借りている冊数を利用者ごとに数える。
func (c *counter) counts(t *testing.T, members []string) map[string]int {
	t.Helper()
	counts := map[string]int{}
	for _, member := range members {
		var n int
		err := suite.Reader.QueryRow(t.Context(), "SELECT count(*) FROM loan l WHERE member_id = $1 AND NOT EXISTS (SELECT 1 FROM loan_return r WHERE r.loan_id = l.loan_id)", c.members[member].String()).Scan(&n)
		require.NoError(t, err)
		counts[member] = n
	}
	return counts
}
