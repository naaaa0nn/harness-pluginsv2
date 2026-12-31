package loan

import (
	"errors"

	"example.com/library/lending/domain/event"
)

// Item は、コマンドが次の状態を返さず、起きたことだけを返す集約である。
//
//sumtype:decl
type Item interface {
	GiveBack() (event.Returned, error)
	item()
}

type (
	Lent      struct{ id string }
	Available struct{}
)

func (i Lent) GiveBack() (event.Returned, error) { return event.Returned{ID: i.id}, nil }
func (Available) GiveBack() (event.Returned, error) {
	return event.Returned{}, errors.New("貸出中でない")
}
func (Lent) item()      {}
func (Available) item() {}
