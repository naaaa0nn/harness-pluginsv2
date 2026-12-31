package rpcerr

import (
	"fmt"

	"connectrpc.com/connect"

	commonv1 "example.com/library/gen/common/v1"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/failure"
)

func New(f failure.Failure) *connect.Error {
	res := connect.NewError(f.Code(), fmt.Errorf("%s", f.Message()))
	for _, r := range f.Reasons() {
		detail, err := connect.NewErrorDetail(&commonv1.Rejection{Field: r.Field(), Reason: r.Reason()})
		if err != nil { // 固定の値を変換できないのは、実装の間違いである
			return connect.NewError(connect.CodeInternal, errors.ErrInternal)
		}
		res.AddDetail(detail)
	}
	return res
}
