// Package txcontext は、トランザクションを ctx で運ぶ。Go の internal の決まりで、crosscutting の外からは使えない。
package txcontext

import (
	"context"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// Transaction は、マネージャーが始めたトランザクションの、読み書きと、始めたレベルだけを見せる。
// pgx.Tx を運ぶと、受け取った側が型アサーションで Commit と接続を取り出せる。
type Transaction interface {
	Exec(ctx context.Context, sql string, args ...any) (pgconn.CommandTag, error)
	Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error)
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
	Serializable() bool
}

type key struct{}

// With は、始めたトランザクションを ctx に入れる。呼ぶのは tx のマネージャーだけである。pool は Transaction を満たさないので渡せない。
func With(ctx context.Context, t Transaction) context.Context {
	return context.WithValue(ctx, key{}, t)
}

func From(ctx context.Context) (Transaction, bool) {
	t, ok := ctx.Value(key{}).(Transaction)
	return t, ok
}
