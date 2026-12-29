// Package errors は、復元の境界が使う関数だけを持つ。
package errors

import "errors"

// Stored は、復元の失敗を内部エラーにする。
func Stored(error, string) error { return errors.New("内部エラー") }
