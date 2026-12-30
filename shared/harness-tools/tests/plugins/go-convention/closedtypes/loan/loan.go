// Package loan は、closedtypes が対象にする型の見本である。
package loan

import (
	"errors"
	"sync"
)

//sumtype:decl
type Loan interface{ sealed() }

type (
	OnLoan   struct{ Borrower BorrowerID }
	Returned struct{ By BorrowerID }
	Lost     struct{}
)

func (OnLoan) sealed()   {}
func (Returned) sealed() {}
func (Lost) sealed()     {}

type Unmarked interface{ hidden() } // 指摘: //sumtype:decl が無い

type Status struct{ v string }

var (
	StatusOnLoan   = Status{"on_loan"}
	StatusReturned = Status{"returned"}
	StatusLost     = Status{"lost"}
)

type Kind string // 指摘: 列挙の外の値を作れる

const (
	KindBook Kind = "book"
	KindDVD  Kind = "dvd"
)

type BorrowerID struct{ v string }

func NewBorrowerID(s string) (BorrowerID, error) {
	if s == "" {
		return BorrowerID{}, errors.New("empty")
	}
	return BorrowerID{s}, nil
}

// Draft は、空の値から始める。
type Draft struct{ note string }

func NewDraft() Draft { return Draft{} }

// NewReturned は、必須の値が空なら拒む。
func NewReturned(id BorrowerID) (Returned, error) {
	if id == (BorrowerID{}) {
		return Returned{}, errors.New("empty")
	}
	return Returned{By: id}, nil
}

func NewAnonymous() (BorrowerID, error) { return BorrowerID{}, nil } // 指摘: 検証を通っていない

type Receipt struct {
	Borrower BorrowerID
	Status   Status
}

// Slip の Memo、Copies、Note は、空のままで意味を持つ。
type Slip struct {
	Receipt Receipt
	Memo    string
	Copies  int
	Note    *string
}

// Failure は、error を土台にできるものを限るために封じる。場合を数えないので、印も値レシーバも求めない。
type Failure interface {
	error
	failure()
}

type Broken struct{ text string }

func (b *Broken) Error() string { return b.text }
func (b *Broken) failure()      {}

func NewFailure() Failure { return &Broken{text: "壊れている"} }

type Desk struct {
	mu   sync.Mutex
	open bool
}

func NewDesk() *Desk { return &Desk{open: true} }

func (d *Desk) Open() bool {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.open
}

// Shelving は、sum type の項目を持つ。
type Shelving struct {
	Loan Loan
	Memo string
}

// Renewals は、項目で分けている。StatusLost が無いことを、値の漏れとして数えられない。
func (s Status) Renewals() (int, error) {
	switch s.v { // 指摘: 封じた値 loan.Status を、包んだ項目で分けている
	case StatusOnLoan.v:
		return 2, nil
	default:
		return 0, errors.New("延長の回数が決まっていない")
	}
}

// Overdue は、メソッドの中でも、封じた値の漏れを見つけることを確かめる。
func (s Status) Overdue() (bool, error) {
	switch s { // 指摘: StatusLost
	case StatusOnLoan:
		return true, nil
	case StatusReturned:
		return false, nil
	default:
		return false, errors.New("延滞の扱いが決まっていない")
	}
}
