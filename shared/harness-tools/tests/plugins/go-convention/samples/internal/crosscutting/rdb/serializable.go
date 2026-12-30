package rdb

import (
	"context"

	"example.com/library/internal/crosscutting/internal/txcontext"
)

func SerializableExecutorFromContext(ctx context.Context) (Executor, error) {
	if t, ok := txcontext.From(ctx); ok && t.Isolation() != "serializable" {
		return nil, ErrNotSerializable
	}
	return ExecutorFromContext(ctx)
}
