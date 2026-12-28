package vo

import (
	"example.com/library/internal/crosscutting/errors"
)

type UserID struct{ v string }

func NewUserID(v string) (UserID, error) {
	if v == "" {
		return UserID{}, errors.Define("空")
	}
	return UserID{v}, nil
}
