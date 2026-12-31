package item

import (
	"cmp"
	"slices"
	"time"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// Item は、蔵書である。空きか貸出中のどちらかである。
// コマンドは、起きたことだけを返す。次の状態は、それを足した履歴から Restore が決める。
//
//sumtype:decl
type Item interface {
	Lend(borrowed event.Borrowed) (event.Lent, error)
	Return(at vo.ReturnedAt) (event.Returned, error)
	sealed()
}

// Restore は、蔵書に起きたことから、いまの蔵書を組み立てる。
// 今の決まりに反する記録でも復元し、おかしい所を一緒に返す。断ると、返すこともできなくなる。
func Restore(id sharedvo.ItemID, history event.History) (Item, []event.Inconsistency) {
	var found []event.Inconsistency
	report := func(number vo.LoanNumber, problem event.Problem) {
		found = append(found, event.NewInconsistency(number, problem))
	}
	returns := map[vo.LoanNumber]event.Returned{} // 対になる貸出を、まだ見ていない返却
	for _, returned := range history.Returns() {
		if _, twice := returns[returned.Number()]; twice {
			report(returned.Number(), event.ProblemReturnAlone)
			continue
		}
		returns[returned.Number()] = returned
	}

	lents := history.Lents()
	slices.SortStableFunc(lents, func(a, b event.Lent) int { return cmp.Compare(a.Number().Value(), b.Number().Value()) })
	next := vo.FirstLoanNumber()
	var last time.Time // この蔵書に、最後に何かが起きた時刻
	happened := func(number vo.LoanNumber, at time.Time) {
		if at.Before(last) {
			report(number, event.ProblemTimeReversed)
			return
		}
		last = at
	}
	var open []event.Lent
	for _, lent := range lents {
		if lent.Number() != next {
			report(lent.Number(), event.ProblemNumberSkipped)
		}
		next = lent.Number().Next()
		happened(lent.Number(), lent.LentAt().Value())
		returned, ok := returns[lent.Number()]
		if !ok {
			open = append(open, lent)
			continue
		}
		delete(returns, lent.Number())
		happened(lent.Number(), returned.ReturnedAt().Value())
	}
	for _, returned := range history.Returns() {
		if _, alone := returns[returned.Number()]; alone {
			report(returned.Number(), event.ProblemReturnAlone)
			delete(returns, returned.Number())
		}
	}

	if len(open) == 0 {
		return available{id: id, next: next, last: last}, found
	}
	current := len(open) - 1 // 番号の最も大きい貸出を、返す対象にする
	for _, lent := range open[:current] {
		report(lent.Number(), event.ProblemOpenTwice)
	}
	return onLoan{id: id, number: open[current].Number(), due: open[current].Due(), last: last}, found
}
