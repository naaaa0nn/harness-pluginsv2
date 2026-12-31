package rpcerr_test

import (
	"testing"

	"connectrpc.com/connect"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/api/internal/rpcerr"
	commonv1 "example.com/library/gen/common/v1"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/failure"
)

func TestNew(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
		err                   error
		wantCode              connect.Code
		wantMessage           string
		wantReason            string
	}{
		{
			id: "f60b21", name: "成否が不明なら、結果の確かめ方を返す",
			description: `Given: コミットの応答が失われ、usecase が確かめ方を付けた
When: 応答に変換する
Then: Unknown と、確かめ方の文面と理由コードを返す`,
			err:      errors.ConfirmBy(errors.OutcomeUnknown(errors.ErrUnavailable), "return_unconfirmed", "もう一度返してください"),
			wantCode: connect.CodeUnknown, wantMessage: "もう一度返してください", wantReason: "return_unconfirmed",
		},
		{
			id: "f60b22", name: "内部の誤りは、事情を返さない",
			description: `Given: 保存値が壊れていた
When: 応答に変換する
Then: Internal と、内部エラーの理由コードだけを返す`,
			err:      errors.Stored(nil, "restore_item"),
			wantCode: connect.CodeInternal, wantMessage: errors.ErrInternal.Error(), wantReason: "internal",
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got := rpcerr.New(failure.Of(tt.err))
			assert.Equal(t, tt.wantCode, got.Code())
			assert.Equal(t, tt.wantMessage, got.Message())
			require.Len(t, got.Details(), 1)
			detail, err := got.Details()[0].Value()
			require.NoError(t, err)
			rejection, ok := detail.(*commonv1.Rejection)
			require.True(t, ok)
			assert.Equal(t, tt.wantReason, rejection.GetReason())
		})
	}
}
