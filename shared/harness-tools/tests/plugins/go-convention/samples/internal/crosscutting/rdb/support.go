package rdb

import (
	"context"
	"fmt"
	"io"
	"strings"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/internal/txcontext"
)

func ExecutorFromContext(ctx context.Context) (Executor, error) {
	if t, ok := txcontext.From(ctx); ok {
		return t, nil
	}
	return nil, ErrNoTransaction
}

func SerializableExecutorFromContext(ctx context.Context) (Executor, error) {
	t, ok := txcontext.From(ctx)
	if !ok {
		return nil, ErrNoTransaction
	}
	if !t.Serializable() {
		return nil, ErrNotSerializable
	}
	return t, nil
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
	switch state := SQLState(err); {
	case state == "40001", state == "40P01", state == "55P03":
		return fmt.Errorf("%w: %w", errors.ErrConflict, err)
	case strings.HasPrefix(state, "57P"), errors.Is(err, io.ErrUnexpectedEOF), errors.Is(err, pgconn.ErrConnClosed):
		return fmt.Errorf("%w: %w", errors.ErrUnavailable, err)
	}
	return err
}

func UUIDColumn(u uuid.UUID) pgtype.UUID { return pgtype.UUID{Bytes: u, Valid: true} }
