# 12種類の失敗を、Go の具体エラーにする

12種類の条件、HTTP と Connect の応答、既定のレベルは、[失敗の種類](../../../../internal/failure-kinds/SKILL.md)の表が決める。ここでは、それを Go の型にする。

## 迷いやすい所

- **正しい呼び方では起こりえない呼び方の間違いは「内部エラー」で定義する。** トランザクションの無い ctx でリポジトリを呼んだ、入れ子のトランザクションを張ろうとした、などである。
- [種類を選ぶとき](../../../../internal/failure-kinds/SKILL.md#種類を選ぶとき)の判断を Go の具体エラーにする。
  - 再認証が必要なら `ErrUnauthenticated`、権限が無いなら `ErrForbidden`。
  - `dto` やドメインが要求のサイズを拒むなら `ErrInvalidInput`。業務が定める数量の上限は `ErrPrecondition`。
  - アプリケーションが未対応の操作や選択肢を拒むなら、`ErrInvalidInput` を種類に指定し、理由コードを持つ具体エラーを `Define` で作る。
- **種類が分からなければ、種類を付けずにそのまま返す。** 応答を確定する境界が、そのエラーを「内部エラー」、理由コード `unclassified` で記録するので、実装者はログを見て、外部エラーと失敗の種類を対応づける翻訳表にエラーを追加するか、実装を直す。近い種類を推測して付けると、分類できなかったエラーに気づけない。

## errors package

標準の `errors` を import してよいのは `internal/crosscutting/errors` だけで、ほかは同じ名前で提供する `Is` と `AsType` を使う。`depguard` が import を制限する。

```go
// Package errors は、失敗の12種類と、それを土台にした具体エラーを定義する。
package errors

import (
	"cmp"
	"context"
	stderrors "errors"
	"slices"
)

// Kind は、失敗の種類である。封じた値なので、この12個のほかには作れない。
type Kind struct {
	order int    // 理由が重なった時に、代表を選ぶ順
	name  string // ログに出す固定の名前
	text  string
}

var (
	ErrCanceled        = Kind{1, "canceled", "中断された"}
	ErrUnauthenticated = Kind{2, "unauthenticated", "認証されていない"}
	ErrForbidden       = Kind{3, "forbidden", "許可されていない"}
	ErrInvalidInput    = Kind{4, "invalid_input", "入力が不正"}
	ErrNotFound        = Kind{5, "not_found", "存在しない"}
	ErrAlreadyExists   = Kind{6, "already_exists", "すでに存在する"}
	ErrPrecondition    = Kind{7, "precondition", "業務の決まりに反する"}
	ErrConflict        = Kind{8, "conflict", "同時更新で競合した"}
	ErrLimitReached    = Kind{9, "limit_reached", "利用上限に達した"}
	ErrTimeout         = Kind{10, "timeout", "時間切れ"}
	ErrUnavailable     = Kind{11, "unavailable", "いまは利用できない"}
	ErrInternal        = Kind{12, "internal", "内部エラーが発生した"}
)

// Error は、具体エラーである。文面は、応答で利用者に見せてよい内容だけを持つ。
type Error struct {
	parent              error // 種類か、項目の名前を付ける前のエラー
	kind                Kind
	reason, text, field string
}

// Define は、理由コードを必ず持つ具体エラーを作る。
func Define(kind Kind, reason, text string) *Error {
	return &Error{parent: kind, kind: kind, reason: reason, text: text}
}

// InField は、値オブジェクトの拒否に、直す項目の API での名前を付ける。
func InField(err error, field string) error {
	concrete, ok := AsType[*Error](err)
	if !ok {
		return err
	}
	return &Error{parent: err, kind: concrete.kind, reason: concrete.reason, text: concrete.text, field: field}
}

type many struct{ errs []error }

// All は、重なった拒否を一つのエラーにする。nil は除き、残らなければ nil を返す。
func All(errs ...error) error {
	errs = slices.DeleteFunc(slices.Clone(errs), func(err error) bool { return err == nil })
	if len(errs) == 0 {
		return nil
	}
	return &many{errs: errs}
}

// Reasons は、エラーが持つ理由をすべて返す。先頭が代表で、種類の順に並ぶ。空にはならない。
func Reasons(err error) []*Error {
	if first, ok := AsType[interface {
		error
		reasons() []*Error
	}](err); ok {
		return first.reasons()
	}
	switch {
	case Is(err, context.Canceled):
		return ErrCanceled.reasons()
	case Is(err, context.DeadlineExceeded):
		return ErrTimeout.reasons()
	default:
		return []*Error{Define(ErrInternal, "unclassified", ErrInternal.text)}
	}
}

func KindOf(err error) Kind { return Reasons(err)[0].kind }

// ErrStoredValue は、保存値か設定が壊れていることを表す。
var ErrStoredValue = Define(ErrInternal, "stored_value_invalid", "保存値か設定を値に戻せない")

// Stored は、保存値と設定から値を復元する境界で、生成関数の拒否を「内部エラー」にする。元の拒否は連鎖に残さない。
// 値は作れたが組み合わせが壊れている時は、nil を渡す。nil でも失敗を返す。待つか読み直せば直る失敗は、値の誤りではないので変えない。
func Stored(err error, failedStep string) error {
	if err != nil && slices.Contains([]Kind{ErrCanceled, ErrConflict, ErrTimeout, ErrUnavailable}, KindOf(err)) {
		return err
	}
	return With(ErrStoredValue, "failed_step", failedStep)
}

// ErrOutcomeUnknown は、変更を依頼した後に、成立したかを確かめられないことを表す。種類ではないので、Define に渡せない。
var ErrOutcomeUnknown = stderrors.New("成否が不明")

type unknown struct {
	error
	reason, text string
}

// OutcomeUnknown は、種類を保ったまま、成否不明の印を付ける。
func OutcomeUnknown(err error) error {
	if err == nil || Is(err, ErrOutcomeUnknown) {
		return err
	}
	return &unknown{error: err, reason: "outcome_unknown", text: "操作が成立したかを確かめられない"}
}

// ConfirmBy は、成否不明の時だけ、結果の確かめ方を操作ごとの理由コードと文面で付ける。ほかのエラーと nil は変えない。
func ConfirmBy(err error, reason, text string) error {
	if !Is(err, ErrOutcomeUnknown) {
		return err
	}
	return &unknown{error: err, reason: reason, text: text}
}

// Confirmation は、最も外側で付けた確かめ方を返す。成否不明でなければ false を返す。
func Confirmation(err error) (reason, text string, ok bool) {
	if u, ok := AsType[*unknown](err); ok {
		return u.reason, u.text, true
	}
	return "", "", false
}

// Attr は、ログに出してよいと決めた値である。
type Attr struct{ Key, Value string }

type annotated struct {
	error
	attr Attr
}

// With は、種類も文面も変えずに、その層だけが知る値を付ける。
func With(err error, key, value string) error {
	if err == nil {
		return nil
	}
	return &annotated{error: err, attr: Attr{Key: key, Value: value}}
}

func AttrsOf(err error) []Attr {
	var attrs []Attr
	for {
		a, ok := AsType[*annotated](err)
		if !ok {
			return attrs
		}
		attrs, err = append(attrs, a.attr), a.error
	}
}

func Is(err, target error) bool               { return stderrors.Is(err, target) }
func AsType[T error](err error) (T, bool)     { return stderrors.AsType[T](err) }
func (k Kind) Error() string                  { return k.text }
func (k Kind) Name() string                   { return k.name }
func (k Kind) reasons() []*Error              { return []*Error{Define(k, k.name, k.text)} }
func (e *Error) Error() string                { return e.text }
func (e *Error) Unwrap() error                { return e.parent }
func (e *Error) Kind() Kind                   { return e.kind }
func (e *Error) Reason() string               { return e.reason }
func (e *Error) Field() string                { return e.field }
func (e *Error) reasons() []*Error            { return []*Error{e} }
func (m *many) Error() string                 { return m.reasons()[0].text }
func (m *many) Unwrap() []error               { return m.errs }
func (u *unknown) Is(target error) bool       { return target == ErrOutcomeUnknown }
func (u *unknown) Unwrap() error              { return u.error }
func (a *annotated) Unwrap() error            { return a.error }

func (m *many) reasons() []*Error {
	var found []*Error
	for _, err := range m.errs {
		found = append(found, Reasons(err)...)
	}
	slices.SortStableFunc(found, func(a, b *Error) int { return cmp.Compare(a.kind.order, b.kind.order) })
	return found
}
```

`errors.ErrConflict` のような種類をそのまま返した時の理由コードは、種類の名前になる。呼び出し元に見分けさせたい拒否には、`Define` で理由コードを付ける。
