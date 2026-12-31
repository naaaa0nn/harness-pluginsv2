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
		id, name, description string
		err                   error
		want                  []string
	}{
		{
			id: "0a11c1", name: "具体エラーは、自分の理由を持つ",
			description: `Given: 具体エラーがある
When: 理由を取り出す
Then: その種類と理由コードを返す`,
			err: errMalformed, want: []string{"invalid_input/malformed/"},
		},
		{
			id: "0a11c2", name: "項目の名前を付けても、理由は一つである",
			description: `Given: 具体エラーに、項目の名前を付けた
When: 理由を取り出す
Then: 理由は一つで、項目の名前が付く`,
			err: errors.InField(errMalformed, "item_id"), want: []string{"invalid_input/malformed/item_id"},
		},
		{
			id: "0a11c3", name: "重なった理由は、渡した順でなく種類の順に並ぶ",
			description: `Given: 受付終了と形式の不正を、この順に重ねた
When: 理由を取り出す
Then: 形式の不正が先に並ぶ`,
			err: errors.All(errClosed, nil, errors.InField(errMalformed, "item_id")), want: []string{"invalid_input/malformed/item_id", "precondition/closed/"},
		},
		{
			id: "0a11c4", name: "翻訳した種類は、元のエラーの種類より優先する",
			description: `Given: 具体エラーを、内部エラーへ翻訳した
When: 理由を取り出す
Then: 内部エラーだけを返す`,
			err: fmt.Errorf("%w: %w", errors.ErrInternal, errMalformed), want: []string{"internal/internal/"},
		},
		{
			id: "0a11c5", name: "ctx の中断と期限切れは、種類になる",
			description: `Given: ctx の期限切れを包んだ
When: 理由を取り出す
Then: 時間切れを返す`,
			err: fmt.Errorf("read: %w", context.DeadlineExceeded), want: []string{"timeout/timeout/"},
		},
		{
			id: "0a11c6", name: "種類の無いエラーは、内部エラーになる",
			description: `Given: 種類を付けていないエラーがある
When: 理由を取り出す
Then: 分類できない内部エラーを返す`,
			err: fmt.Errorf("unknown"), want: []string{"internal/unclassified/"},
		},
		{
			id: "0a11c7", name: "nil でも、空にならない",
			description: `Given: エラーが無い
When: 理由を取り出す
Then: 分類できない内部エラーを返す`,
			err: nil, want: []string{"internal/unclassified/"},
		},
		{
			id: "0a11c8", name: "属性と成否不明の印は、理由を変えない",
			description: `Given: 具体エラーに、成否不明の印と属性を付けた
When: 理由を取り出す
Then: 元の理由だけを返す`,
			err: errors.With(errors.OutcomeUnknown(errClosed), "n", "3"), want: []string{"precondition/closed/"},
		},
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
		id, name, description string
		err                   error
		want                  errors.Kind
		stored                bool
	}{
		{
			id: "5b0e01", name: "生成関数の拒否は、内部エラーになる",
			description: `Given: 生成関数が、保存値を断った
When: 復元の境界で、失敗を付け替える
Then: 保存値の破損として返し、元の拒否は残さない`,
			err: errMalformed, want: errors.ErrInternal, stored: true,
		},
		{
			id: "5b0e02", name: "nil でも、失敗を返す",
			description: `Given: 値は作れたが、組み合わせが壊れていた
When: 復元の境界で、失敗を付け替える
Then: 保存値の破損として返す`,
			err: nil, want: errors.ErrInternal, stored: true,
		},
		{
			id: "5b0e03", name: "依存先の停止は、種類を変えない",
			description: `Given: 依存先が止まっていて読めなかった
When: 復元の境界で、失敗を付け替える
Then: 種類を変えずに返す`,
			err: errors.ErrUnavailable, want: errors.ErrUnavailable, stored: false,
		},
		{
			id: "5b0e04", name: "中断は、種類を変えない",
			description: `Given: 読む途中で中断した
When: 復元の境界で、失敗を付け替える
Then: 種類を変えずに返す`,
			err: context.Canceled, want: errors.ErrCanceled, stored: false,
		},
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

func TestConfirmBy(t *testing.T) {
	t.Parallel()
	specific := errors.ConfirmBy(errors.OutcomeUnknown(errors.ErrTimeout), "borrow_unconfirmed", "一覧で確かめる")
	tests := []struct {
		id, name, description string
		err                   error
		wantUnknown           bool
		wantReason, wantText  string
		wantKind              errors.Kind
	}{
		{
			id: "2e9c01", name: "成否不明に、確かめ方を付ける",
			description: `Given: コミットの成否が不明である
When: 操作ごとの確かめ方を付ける
Then: 種類は変わらず、確かめ方を取り出せる`,
			err: specific, wantUnknown: true, wantReason: "borrow_unconfirmed", wantText: "一覧で確かめる", wantKind: errors.ErrTimeout,
		},
		{
			id: "2e9c02", name: "後から汎用の印を付けても、確かめ方を上書きしない",
			description: `Given: 確かめ方を付けた成否不明である
When: 外側で、もう一度成否不明の印を付ける
Then: 先に付けた確かめ方が残る`,
			err: errors.OutcomeUnknown(specific), wantUnknown: true, wantReason: "borrow_unconfirmed", wantText: "一覧で確かめる", wantKind: errors.ErrTimeout,
		},
		{
			id: "2e9c03", name: "成否が分かっている失敗には、何も付けない",
			description: `Given: 業務の拒否である
When: 操作ごとの確かめ方を付ける
Then: 元の拒否のまま返る`,
			err: errors.ConfirmBy(errClosed, "borrow_unconfirmed", "一覧で確かめる"), wantKind: errors.ErrPrecondition,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			reason, text, ok := errors.Confirmation(tt.err)
			assert.Equal(t, []any{tt.wantReason, tt.wantText, tt.wantUnknown}, []any{reason, text, ok})
			assert.Equal(t, tt.wantUnknown, errors.Is(tt.err, errors.ErrOutcomeUnknown))
			assert.Equal(t, tt.wantKind, errors.KindOf(tt.err))
		})
	}
}

func TestDecoratorsKeepNil(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		got                   error
	}{
		{id: "2e9c11", name: "確かめ方", description: "Given: 成功した\nWhen: 確かめ方を付ける\nThen: 成功のままである", got: errors.ConfirmBy(nil, "borrow_unconfirmed", "一覧で確かめる")},
		{id: "2e9c12", name: "成否不明の印", description: "Given: 成功した\nWhen: 成否不明の印を付ける\nThen: 成功のままである", got: errors.OutcomeUnknown(nil)},
		{id: "2e9c13", name: "属性", description: "Given: 成功した\nWhen: 属性を付ける\nThen: 成功のままである", got: errors.With(nil, "n", "1")},
		{id: "2e9c14", name: "項目の名前", description: "Given: 成功した\nWhen: 項目の名前を付ける\nThen: 成功のままである", got: errors.InField(nil, "item_id")},
		{id: "2e9c15", name: "重ね合わせ", description: "Given: どの確認も成功した\nWhen: 失敗を重ねる\nThen: 成功のままである", got: errors.All(nil, nil)},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			assert.NoError(t, tt.got)
		})
	}
}
