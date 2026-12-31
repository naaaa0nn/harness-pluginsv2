package loan

import (
	"errors"

	"example.com/library/lending/domain/event"
)

// Item は、コマンドが次の状態を返さず、起きたことだけを返す集約である。
//
//sumtype:decl
type Item interface {
	GiveBack() (event.ReturnedEvent, error)
	item()
}

type (
	Lent      struct{ id string }
	Available struct{}
)

func (i Lent) GiveBack() (event.ReturnedEvent, error) { return event.ReturnedEvent{ID: i.id}, nil }
func (Available) GiveBack() (event.ReturnedEvent, error) {
	return event.ReturnedEvent{}, errors.New("貸出中でない")
}

// Extend は、名前が Event で終わらないイベントを返す。
func (i Lent) Extend() (event.Extended, error) { return event.Extended{ID: i.id}, nil } // 指摘: Extend が返す業務イベント Extended の名前が、Event で終わらない。何が起きたかの後に Event を付ける
func (Lent) item()                             {}
func (Available) item()                        {}
