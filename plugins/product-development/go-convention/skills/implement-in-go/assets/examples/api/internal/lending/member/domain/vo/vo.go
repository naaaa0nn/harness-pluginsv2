// Package vo は、利用者の値オブジェクトである。
package vo

import (
	"example.com/library/internal/crosscutting/errors"
)

var ErrNegativeLentCount = errors.Define(errors.ErrInvalidInput, "lent_count_negative", "借りている冊数が負")

// LentCount は、借りている冊数である。上限は確かめない。上限を超えた記録も読めるようにするためである。
type LentCount struct{ n int }

func NewLentCount(n int) (LentCount, error) {
	if n < 0 {
		return LentCount{}, ErrNegativeLentCount
	}
	return LentCount{n}, nil
}

func (c LentCount) Value() int      { return c.n }
func (c LentCount) Next() LentCount { return LentCount{c.n + 1} }
