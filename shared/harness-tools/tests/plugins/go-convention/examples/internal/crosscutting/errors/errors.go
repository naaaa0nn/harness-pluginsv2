// Package errors は、失敗の種類と、それを土台にした具体エラーを定義する。
// 例を小さく保つため、見本が使う二つの種類だけを持つ。
package errors

// Kind は、失敗の種類である。
type Kind struct{ text string }

var (
	ErrInvalidInput = Kind{text: "入力が不正"}
	ErrPrecondition = Kind{text: "業務の決まりに反する"}
)

// Error は、具体エラーである。文面は、応答で利用者に見せてよい内容だけを持つ。
type Error struct {
	kind         Kind
	reason, text string
}

func Define(kind Kind, reason, text string) *Error {
	return &Error{kind: kind, reason: reason, text: text}
}

func (k Kind) Error() string   { return k.text }
func (e *Error) Error() string { return e.text }
func (e *Error) Unwrap() error { return e.kind }
