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

// ExecutorFromContext は、tx が始めたトランザクションを取り出す。
func ExecutorFromContext(ctx context.Context) (Executor, error) {
	if t, ok := txcontext.From(ctx); ok {
		return t, nil
	}
	return nil, ErrNoTransaction
}

// Translate は、PostgreSQL の失敗を、失敗の種類へ翻訳する。制約の違反は、constraints の具体エラーにする。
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

// UUIDColumn は、ID を sqlc の引数の型にする。
func UUIDColumn(u uuid.UUID) pgtype.UUID { return pgtype.UUID{Bytes: u, Valid: true} }
