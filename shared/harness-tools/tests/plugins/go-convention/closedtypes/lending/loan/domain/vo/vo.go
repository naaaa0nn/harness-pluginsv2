// Package vo は、読む側も使える、値の見本である。
package vo

import "errors"

//sumtype:decl
type Due interface{ sealed() }

type (
	DueOn   struct{ Day int }
	Overdue struct{ Days int }
)

func (DueOn) sealed()   {}
func (Overdue) sealed() {}

type Shelf struct{ v string }

var (
	ShelfOpen   = Shelf{"open"}
	ShelfClosed = Shelf{"closed"}
)

// Period は、自分の型を返すメソッドを持つ値オブジェクトである。集約ではない。
type Period struct {
	days int
	unit Unit
}

type Unit struct{ v string }

var (
	UnitDay  = Unit{"day"}
	UnitWeek = Unit{"week"}
)

func NewPeriod(days int, unit Unit) Period { return Period{days: days, unit: unit} }

func (p Period) Longer() Period { return Period{days: p.days + 1, unit: p.unit} }
func (p Period) Unit() Unit     { return p.unit }

// Count は、検証して作る値である。
type Count struct{ n int }

func NewCount(n int) (Count, error) {
	if n < 0 {
		return Count{}, errors.New("負")
	}
	return Count{n: n}, nil
}
