// Package vo は、二つ以上の集約が使う値オブジェクトである。
package vo

import (
	"uuid"

	"example.com/library/internal/crosscutting/errors"
)

// ErrMalformedBookID は、公開すると決めた理由コードを持つ。
var ErrMalformedBookID = errors.Define(errors.ErrInvalidInput, "本の ID の形式が不正").
	WithRejections(errors.Rejection{Reason: "malformed"})

type UserID struct{ v uuid.UUID }

func NewUserIDFromUUID(u uuid.UUID) UserID { return UserID{u} }
func (u UserID) Value() uuid.UUID          { return u.v }
func (u UserID) String() string            { return u.v.String() }

type BookID struct{ v uuid.UUID }

func NewBookIDFromUUID(u uuid.UUID) BookID { return BookID{u} }
func (b BookID) Value() uuid.UUID          { return b.v }
func (b BookID) String() string            { return b.v.String() }

func ParseBookID(s string) (BookID, error) {
	u, err := uuid.Parse(s)
	if err != nil {
		return BookID{}, ErrMalformedBookID
	}
	return BookID{u}, nil
}
