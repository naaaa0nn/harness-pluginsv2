// Package result は、型引数を持つ sum type の見本である。
package result

//sumtype:decl
type Result[T any] interface{ sealed(T) }

type (
	Ok[T any]     struct{ Value T }
	Failed[T any] struct{ Reason string }
)

func (Ok[T]) sealed(T)     {}
func (Failed[T]) sealed(T) {}

type Box[T any] struct{ v T }

func NewBox[T any](v T) Box[T] { return Box[T]{v} }
