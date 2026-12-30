package errors_test

import (
	"context"
	"fmt"
	"testing"

	"github.com/stretchr/testify/assert"

	"example.com/library/internal/crosscutting/errors"
)

var (
	errMalformed = errors.Define(errors.ErrInvalidInput, "malformed", "形式が不正")
	errClosed    = errors.Define(errors.ErrPrecondition, "closed", "受付が終わっている")
)

func reasons(err error) []string {
	var got []string
	for _, r := range errors.Reasons(err) {
		got = append(got, r.Kind().Name()+"/"+r.Reason()+"/"+r.Field())
	}
	return got
}

func TestReasons(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name string
		err      error
		want     []string
	}{
		{"0a11c1", "具体エラーは、自分の理由を持つ", errMalformed, []string{"invalid_input/malformed/"}},
		{"0a11c2", "項目の名前を付けても、理由は一つである", errors.InField(errMalformed, "book_id"), []string{"invalid_input/malformed/book_id"}},
		{"0a11c3", "重なった理由は、渡した順でなく種類の順に並ぶ", errors.All(errClosed, nil, errors.InField(errMalformed, "book_id")), []string{"invalid_input/malformed/book_id", "precondition/closed/"}},
		{"0a11c4", "翻訳した種類は、元のエラーの種類より優先する", fmt.Errorf("%w: %w", errors.ErrInternal, errMalformed), []string{"internal/internal/"}},
		{"0a11c5", "ctx の中断と期限切れは、種類になる", fmt.Errorf("read: %w", context.DeadlineExceeded), []string{"timeout/timeout/"}},
		{"0a11c6", "種類の無いエラーは、内部エラーになる", fmt.Errorf("unknown"), []string{"internal/unclassified/"}},
		{"0a11c7", "nil でも、空にならない", nil, []string{"internal/unclassified/"}},
		{"0a11c8", "属性と成否不明の印は、理由を変えない", errors.With(errors.OutcomeUnknown(errClosed), "n", "3"), []string{"precondition/closed/"}},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.Equal(t, tt.want, reasons(tt.err))
		})
	}
}

func TestStored(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name string
		err      error
		want     errors.Kind
		stored   bool
	}{
		{"5b0e01", "生成関数の拒否は、内部エラーになる", errMalformed, errors.ErrInternal, true},
		{"5b0e02", "nil でも、失敗を返す", nil, errors.ErrInternal, true},
		{"5b0e03", "依存先の停止は、種類を変えない", errors.ErrUnavailable, errors.ErrUnavailable, false},
		{"5b0e04", "中断は、種類を変えない", context.Canceled, errors.ErrCanceled, false},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got := errors.Stored(tt.err, "restore")
			assert.Equal(t, tt.want, errors.KindOf(got))
			assert.Equal(t, tt.stored, errors.Is(got, errors.ErrStoredValue))
			assert.NotErrorIs(t, got, errMalformed)
		})
	}
}

func TestOutcomeUnknown(t *testing.T) {
	t.Parallel()
	specific := errors.ConfirmBy(errors.OutcomeUnknown(errors.ErrTimeout), "borrow_unconfirmed", "一覧で確かめる")
	for _, err := range []error{specific, errors.OutcomeUnknown(specific)} { // 後から汎用の印を付けても、上書きしない
		reason, text, ok := errors.Confirmation(err)
		assert.Equal(t, []any{"borrow_unconfirmed", "一覧で確かめる", true}, []any{reason, text, ok})
		assert.ErrorIs(t, err, errors.ErrOutcomeUnknown)
		assert.Equal(t, errors.ErrTimeout, errors.KindOf(err))
	}
	assert.Equal(t, errClosed, errors.ConfirmBy(errClosed, "borrow_unconfirmed", "一覧で確かめる"))
	assert.NoError(t, errors.ConfirmBy(nil, "borrow_unconfirmed", "一覧で確かめる"))
	assert.NoError(t, errors.OutcomeUnknown(nil))
	assert.NoError(t, errors.With(nil, "n", "1"))
	assert.NoError(t, errors.InField(nil, "book_id"))
	assert.NoError(t, errors.All(nil, nil))
}
