package vo

import (
	"uuid"

	"example.com/library/internal/crosscutting/errors"
)

var ErrMalformedItemID = errors.Define(errors.ErrInvalidInput, "item_id_malformed", "蔵書の ID の形式が不正")

// ItemID は、蔵書の一冊の ID である。
type ItemID struct{ v uuid.UUID }

func NewItemIDFromUUID(u uuid.UUID) ItemID { return ItemID{u} }
func (i ItemID) Value() uuid.UUID          { return i.v }

func ParseItemID(s string) (ItemID, error) {
	u, err := uuid.Parse(s)
	if err != nil {
		return ItemID{}, ErrMalformedItemID
	}
	return ItemID{u}, nil
}
