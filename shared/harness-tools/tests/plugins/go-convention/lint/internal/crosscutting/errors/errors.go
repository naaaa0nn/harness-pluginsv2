// Package errors は、エラーの分類を持つ。
package errors

import (
	"errors"
	"math/rand" // lint: math/rand/v2 を使う
)

// ErrMissing は、対象が無いことを表す。
var ErrMissing = errors.New("対象が無い")

// Is は、標準の Is である。
func Is(err, target error) bool { return errors.Is(err, target) }

// Roll は、例外の範囲を確かめる。
func Roll() int { return rand.Int() }
