// Package integrationtest は、テストのトランザクションを始める。
package integrationtest

import (
	"context"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// Begin は、読み取り専用のトランザクションを始める。
func Begin(ctx context.Context, pool *pgxpool.Pool) (pgx.Tx, error) {
	return pool.BeginTx(ctx, pgx.TxOptions{AccessMode: pgx.ReadOnly})
}
