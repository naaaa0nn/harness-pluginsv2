// Package rpcerr は、失敗を Connect の応答に移す。
package rpcerr

import (
	"connectrpc.com/connect"

	"example.com/library/internal/crosscutting/errors"
)

var codes = map[error]connect.Code{
	errors.ErrInvalidInput:    connect.CodeInvalidArgument,
	errors.ErrUnauthenticated: connect.CodeUnauthenticated,
	errors.ErrForbidden:       connect.CodePermissionDenied,
	errors.ErrNotFound:        connect.CodeNotFound,
	errors.ErrAlreadyExists:   connect.CodeAlreadyExists,
	errors.ErrPrecondition:    connect.CodeFailedPrecondition,
	errors.ErrRateLimited:     connect.CodeResourceExhausted,
	errors.ErrUnimplemented:   connect.CodeUnimplemented,
	errors.ErrCanceled:        connect.CodeCanceled,
	errors.ErrConflict:        connect.CodeAborted,
	errors.ErrExhausted:       connect.CodeResourceExhausted,
	errors.ErrTimeout:         connect.CodeDeadlineExceeded,
	errors.ErrUnavailable:     connect.CodeUnavailable,
	errors.ErrOutcomeUnknown:  connect.CodeUnknown,
	errors.ErrInternal:        connect.CodeInternal,
	errors.ErrUnclassified:    connect.CodeInternal,
}

func Code(err error) (connect.Code, bool) {
	code, ok := codes[errors.Category(err)]
	return code, ok
}
