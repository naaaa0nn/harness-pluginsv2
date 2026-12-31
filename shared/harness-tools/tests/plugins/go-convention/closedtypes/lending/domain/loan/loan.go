// Package domain は、closedtypes が置き場で見分ける、集約の見本である。
package loan

import (
	"context"
	"errors"
	"maps"
)

//sumtype:decl
type Loan interface {
	Return() (ReturnResult, error)
	Extend() (ReturnResult, bool)
	Notes() (Loan, bool)
	Shelf() (string, bool)
	Status() Status
	sealed()
}

type ReturnResult struct{ Next Loan }

// Repository は、集約のリポジトリの interfaceである。満たす型は、この package に無い。
type Repository interface {
	Find(ctx context.Context, id LoanID) (Loan, error)
	FindBorrower(ctx context.Context, id LoanID) (Borrower, error)
	FindStatus(ctx context.Context, id LoanID) (Status, error)
}

// Step は、集約が決めた「次にすること」である。集約の状態ではない。
//
//sumtype:decl
type Step interface{ step() }

type (
	Notify struct{ Kind Notice }
	Finish struct{}
)

func (Notify) step() {}
func (Finish) step() {}

// Notice は、知らせの種類である。
type Notice struct{ v string }

var (
	NoticeMail = Notice{"mail"}
	NoticeSMS  = Notice{"sms"}
)

// Borrower は、一つの型で足りる集約である。
type Borrower struct{ rank Status }

func (b Borrower) Rank() Status { return b.rank }
func (b Borrower) Next() Step   { return Finish{} }

type LoanID struct{ v string }

func NewLoanID(s string) (LoanID, error) {
	if s == "" {
		return LoanID{}, errors.New("empty")
	}
	return LoanID{s}, nil
}

func (id *LoanID) UnmarshalText(b []byte) error { // 指摘: 業務の型の UnmarshalText は、その値に固有のメソッドでない
	parsed, err := NewLoanID(string(b))
	if err != nil {
		return err
	}
	*id = parsed
	return nil
}

func (id *LoanID) Replace(s string) { // 指摘: LoanID のメソッドが、ポインタで受けている
	id.v = s // 指摘: 元の値を持つ側からも変わって見える
}

type Status struct{ v string }

var (
	StatusOnLoan   = Status{"on_loan"}
	StatusReturned = Status{"returned"}
)

type OnLoan struct {
	version int
	notes   map[string]string
}

type Returned struct{}

func (l OnLoan) Return() (ReturnResult, error) { return ReturnResult{Next: Returned{}}, nil }

// Extend は、コピーの項目だけを変える。元の値は変わらない。
func (l OnLoan) Extend() (ReturnResult, bool) {
	next := l
	next.version++
	next.notes = maps.Clone(l.notes)
	next.notes["extended"] = "yes"
	delete(next.notes, "old")
	return ReturnResult{Next: next}, true
}

func (l OnLoan) Notes() (Loan, bool) {
	next := l
	next.notes["shared"] = "yes" // 指摘: 元の値を持つ側からも変わって見える
	delete(next.notes, "old")    // 指摘: 元の値を持つ側からも変わって見える
	return next, true
}

func (OnLoan) Shelf() (string, bool) { return "", false }
func (OnLoan) Status() Status        { return StatusOnLoan }
func (OnLoan) sealed()               {}

func (Returned) Return() (ReturnResult, error) {
	return ReturnResult{}, errors.New("返却済み")
}

func (Returned) Extend() (ReturnResult, bool) {
	return ReturnResult{Next: nil}, true // 指摘: nil を入れている
}
func (l Returned) Notes() (Loan, bool) { return l, false }
func (Returned) Shelf() (string, bool) { return "A", true }
func (Returned) Status() Status        { return StatusReturned }
func (Returned) sealed()               {}

func advance(l *OnLoan) {
	l.version++                             // 指摘: 元の値を持つ側からも変わって見える
	*l = OnLoan{version: 2, notes: l.notes} // 指摘: ポインタ越しに置き換える
}

// build は、作っている途中の値を埋める。まだ、ほかから見えない。
func build(notes map[string]string) OnLoan {
	l := OnLoan{version: 1, notes: map[string]string{}}
	for k, v := range notes {
		l.notes[k] = v
	}
	return l
}

func sharedLiteral(l OnLoan) OnLoan {
	next := OnLoan{version: l.version, notes: l.notes}
	next.notes["shared"] = "yes" // 指摘: 元の値を持つ側からも変わって見える
	return next
}

func isReturned(l Loan) bool { return l.Status() == StatusReturned }
