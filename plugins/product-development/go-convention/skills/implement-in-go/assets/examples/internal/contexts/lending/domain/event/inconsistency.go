package event

import "example.com/library/internal/contexts/lending/domain/vo"

// Problem は、記録のおかしさの種類である。
type Problem struct{ v string }

var (
	ProblemOpenTwice     = Problem{"open_twice"}     // 返していない貸出が、ほかにもある
	ProblemNumberSkipped = Problem{"number_skipped"} // 貸出の番号が、1から一つずつ増えていない
	ProblemTimeReversed  = Problem{"time_reversed"}  // 直前に起きたことより、時刻が前である
	ProblemReturnAlone   = Problem{"return_alone"}   // 返したことに、対になる貸出が無い
)

func (p Problem) Value() string { return p.v }

// Inconsistency は、記録のおかしい所である。復元は止めず、おかしい所をこれで知らせる。
type Inconsistency struct {
	number  vo.LoanNumber
	problem Problem
}

func NewInconsistency(number vo.LoanNumber, problem Problem) Inconsistency {
	return Inconsistency{number: number, problem: problem}
}

func (i Inconsistency) Number() vo.LoanNumber { return i.number }
func (i Inconsistency) Problem() Problem      { return i.problem }
