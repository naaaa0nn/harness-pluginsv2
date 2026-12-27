package vo

import (
	"example.com/library/internal/crosscutting/errors"
)

type UserNo struct{ v string }

func NewUserNo(v string) (UserNo, error) {
	if v == "" {
		return UserNo{}, errors.Define("空")
	}
	return UserNo{v}, nil
}
