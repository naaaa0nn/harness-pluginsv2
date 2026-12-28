// Package vo は、読む側も使える、値の見本である。
package vo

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
