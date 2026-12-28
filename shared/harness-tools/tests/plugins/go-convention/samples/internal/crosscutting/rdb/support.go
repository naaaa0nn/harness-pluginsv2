package rdb

import (
	"context"
	"fmt"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"

	"example.com/library/internal/crosscutting/errors"
)

type executorKey struct{}

func WithExecutor(ctx context.Context, e Executor) context.Context {
	return context.WithValue(ctx, executorKey{}, e)
}

func ExecutorFromContext(ctx context.Context) (Executor, error) {
	if e, ok := ctx.Value(executorKey{}).(Executor); ok {
		return e, nil
	}
	return nil, ErrNoTransaction
}

// Translate は、見本が使う対応だけを翻訳する。
func Translate(ctx context.Context, err error, constraints Constraints) error {
	if ctx.Err() != nil {
		return ctx.Err()
	}
	if errors.Is(err, pgx.ErrNoRows) {
		return fmt.Errorf("%w: %w", errors.ErrNotFound, err)
	}
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok {
		if specific, ok := constraints[pgErr.ConstraintName]; ok {
			return fmt.Errorf("%w: %w", specific, err)
		}
	}
	return err
}

func UUIDColumn(u uuid.UUID) pgtype.UUID { return pgtype.UUID{Bytes: u, Valid: true} }
