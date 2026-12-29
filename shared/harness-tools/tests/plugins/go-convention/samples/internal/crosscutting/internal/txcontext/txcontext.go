// Package txcontext は、トランザクションを ctx で運ぶ。Go の internal の決まりで、crosscutting の外からは使えない。
package txcontext

import (
	"context"

	"github.com/jackc/pgx/v5"
)

type key struct{}

// With は、始めたトランザクションを ctx に入れる。呼ぶのは tx のマネージャーだけである。pool は pgx.Tx を満たさないので渡せない。
func With(ctx context.Context, t pgx.Tx) context.Context {
	return context.WithValue(ctx, key{}, t)
}

func From(ctx context.Context) (pgx.Tx, bool) {
	t, ok := ctx.Value(key{}).(pgx.Tx)
	return t, ok
}
