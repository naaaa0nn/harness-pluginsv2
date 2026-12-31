// Package interceptor は、どの RPC にも通す処理である。結果の記録と認証を行う。
package interceptor

import (
	"context"
	"log/slog"
	"net/http"
	"time"

	"connectrpc.com/connect"

	"example.com/library/api/internal/authn"
	"example.com/library/api/internal/rpcerr"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/failure"
	"example.com/library/internal/crosscutting/log"
)

// OperationLogger は、結果を一度だけ記録し、失敗と panic を応答に翻訳する。いちばん外側に置く。
// 貸出の記録は個人の読書の記録なので、読み取りの成功も一件ずつ残す。
func OperationLogger(logger *slog.Logger, now func() time.Time, requestID func() string) connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (res connect.AnyResponse, err error) {
			started := now()
			op := log.Operation{
				ActorType: "unauthenticated",
				Name:      req.Spec().Procedure,
				RequestID: requestID(),
			}
			ctx = log.WithOperation(ctx, &op)
			var panicked []slog.Attr
			defer func() {
				if recover() != nil { // 値には秘密が混ざりうるので、使わない
					panicked = log.CrashAttrs()
					err = errors.ErrInternal
				}
				if err == nil {
					if op.Outcome == "" {
						op.Outcome = "success"
					}
					logger.LogAttrs(ctx, slog.LevelInfo, "RPCの結果を確認した", op.Attrs(now().Sub(started))...)
					return
				}
				f := failure.Of(err)
				op.Outcome = f.Outcome()
				attrs := append(op.Attrs(now().Sub(started)), slog.String("code", f.Code().String()))
				attrs = append(append(attrs, f.Attrs()...), panicked...)
				logger.LogAttrs(ctx, f.Level(failure.Answered), "RPCを完了できなかった", attrs...)
				res, err = nil, rpcerr.New(f)
			}()
			return next(ctx, req)
		}
	}
}

// Authenticate は、トークンを検証し、主体を ctx に載せる。
func Authenticate(verify func(context.Context, http.Header) (authn.Subject, error)) connect.UnaryInterceptorFunc {
	return func(next connect.UnaryFunc) connect.UnaryFunc {
		return func(ctx context.Context, req connect.AnyRequest) (connect.AnyResponse, error) {
			subject, err := verify(ctx, req.Header())
			if err != nil {
				return nil, err
			}
			if op := log.OperationFromContext(ctx); op != nil {
				op.ActorType, op.ActorID = "user", subject.InternalID()
			}
			return next(authn.WithSubject(ctx, subject), req)
		}
	}
}
