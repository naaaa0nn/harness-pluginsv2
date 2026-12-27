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

type Receipt struct {
	Borrower BorrowerID
	Status   Status
}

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
