package log

import (
	"context"
	"log/slog"
	"time"
	"uuid"
)

type OperationID uuid.UUID

func (id OperationID) Value() uuid.UUID { return uuid.UUID(id) }

type Operation struct {
	ActorType    string
	ActorID      string
	OnBehalfOfID string
	Name         string
	RequestID    string
	OperationID  OperationID
	Target       slog.Attr // 固定キーと検証済みの ID
	Outcome      string    // 失敗では failure.Failure の Outcome を入れる
}

type operationKey struct{}

func WithOperation(ctx context.Context, operation *Operation) context.Context {
	return context.WithValue(ctx, operationKey{}, operation)
}

func OperationFromContext(ctx context.Context) *Operation {
	if operation, ok := ctx.Value(operationKey{}).(*Operation); ok {
		return operation
	}
	return nil // 境界を通らない呼び出しでは、記録用の値が無い
}

func (o Operation) Attrs(duration time.Duration) []slog.Attr {
	attrs := []slog.Attr{
		slog.String("actor_type", o.ActorType),
		slog.String("operation", o.Name),
		slog.String("outcome", o.Outcome),
		slog.Int64("duration_ms", duration.Milliseconds()),
	}
	if o.RequestID != "" {
		attrs = append(attrs, slog.String("request_id", o.RequestID))
	}
	if o.OperationID != (OperationID{}) {
		attrs = append(attrs, slog.String("operation_id", o.OperationID.Value().String()))
	}
	if o.ActorID != "" {
		attrs = append(attrs, slog.String("actor_id", o.ActorID))
	}
	if o.OnBehalfOfID != "" {
		attrs = append(attrs, slog.String("on_behalf_of_id", o.OnBehalfOfID))
	}
	if o.Target.Key != "" {
		attrs = append(attrs, o.Target)
	}
	return attrs
}
