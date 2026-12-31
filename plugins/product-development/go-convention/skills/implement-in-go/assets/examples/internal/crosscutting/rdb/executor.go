package rdb

import (
	"context"

	pgx "github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"example.com/library/internal/crosscutting/errors"
)

// Executor は、トランザクションの中で読み書きする。sqlc の DBTX を満たす。
type Executor interface {
	Exec(ctx context.Context, sql string, args ...any) (pgconn.CommandTag, error)
	Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error)
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

// ErrNoTransaction は、トランザクションの無い ctx から Executor を求めた呼び方の間違いである。
var ErrNoTransaction = errors.Define(errors.ErrInternal, "tx_missing", "コンテキストにトランザクションが無い")
