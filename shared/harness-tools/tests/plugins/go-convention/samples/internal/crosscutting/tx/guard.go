package tx

import (
	"context"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// guard は、fn に渡すトランザクションである。DB が返した 40001 と 40P01 を覚え、fn が付け替えても飲み込んでも、やり直しを決められるようにする。
// inner を埋め込まない。埋め込むと pgx.Tx を満たし、型アサーションで Commit と接続を取り出せる。
type guard struct {
	inner        pgx.Tx
	serializable bool
	lost         error
}

func (g *guard) note(err error) {
	if g.lost == nil && undone(err) {
		g.lost = err
	}
}

func (g *guard) Serializable() bool { return g.serializable }

func (g *guard) Exec(ctx context.Context, sql string, args ...any) (pgconn.CommandTag, error) {
	tag, err := g.inner.Exec(ctx, sql, args...)
	g.note(err)
	return tag, err
}

func (g *guard) Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error) {
	rows, err := g.inner.Query(ctx, sql, args...) //nolint:rowserrcheck // 読み終わりの失敗は、guardedRows が覚える
	g.note(err)
	return guardedRows{Rows: rows, guard: g}, err
}

func (g *guard) QueryRow(ctx context.Context, sql string, args ...any) pgx.Row {
	return guardedRow{inner: g.inner.QueryRow(ctx, sql, args...), guard: g}
}

type guardedRows struct {
	pgx.Rows
	guard *guard
}

func (r guardedRows) Close() {
	r.Rows.Close()
	r.guard.note(r.Err())
}

// Conn は、接続を渡さない。
func (r guardedRows) Conn() *pgx.Conn { return nil }

type guardedRow struct {
	inner pgx.Row
	guard *guard
}

func (r guardedRow) Scan(dest ...any) error {
	err := r.inner.Scan(dest...)
	r.guard.note(err)
	return err
}
