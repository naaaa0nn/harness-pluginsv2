package event

import (
	"slices"
	"time"
)

// History は、一冊の蔵書か、一人の借り手に起きたことのすべてである。
type History struct {
	lents   []Lent
	returns []Returned
}

func NewHistory(lents []Lent, returns []Returned) History {
	return History{lents: slices.Clone(lents), returns: slices.Clone(returns)}
}

func (h History) Lents() []Lent       { return slices.Clone(h.lents) }
func (h History) Returns() []Returned { return slices.Clone(h.returns) }

// Until は、t までに起きたことだけにする。復元すると、t の時点の集約になる。
func (h History) Until(t time.Time) History {
	return History{
		lents:   slices.DeleteFunc(h.Lents(), func(e Lent) bool { return e.at.Value().After(t) }),
		returns: slices.DeleteFunc(h.Returns(), func(e Returned) bool { return e.at.Value().After(t) }),
	}
}
