package tx

import (
	"context"
	"regexp"
	"slices"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// control は、トランザクションを始める、終わらせる、分ける文に当たる。空白、空の文、コメントの後にあっても当たる。
// ブロックコメントは入れ子になるので、終わりを一つに決めない。見逃さない代わりに、先頭とは別のコメントの直後にこの語がある文も拒む。
var control = regexp.MustCompile(`(?is)^(?:[\s\v;]|--[^\r\n]*[\r\n]|/\*.*?\*/)*(?:begin|start|commit|end|abort|rollback|savepoint|release|prepare)\b`)

// guard は、fn が DB に触れる唯一の出入口である。Exec と QueryRow も Query を通す。
// Query は、引数が無くても拡張プロトコルで送るので、一度に一文しか送れない。
type guard struct {
	conn  *pgx.Conn
	level string
	stop  error // もう何も送らない理由。fn の結果より優先する
}

func (g *guard) Isolation() string { return g.level }

func (g *guard) Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error) {
	if g.stop == nil && (control.MatchString(sql) || slices.ContainsFunc(args, rewrites)) {
		g.stop = ErrControl
	}
	if g.stop != nil {
		return stopped{Rows: nil, err: g.stop}, g.stop
	}
	rows, err := g.conn.Query(ctx, sql, args...) //nolint:rowserrcheck // 読み終わりの失敗は、guardedRows が見る
	g.note(err)
	return guardedRows{Rows: rows, guard: g}, err
}

func (g *guard) Exec(ctx context.Context, sql string, args ...any) (pgconn.CommandTag, error) {
	rows, _ := g.Query(ctx, sql, args...) //nolint:errcheck // 失敗は、rows.Err で返す
	rows.Close()
	return rows.CommandTag(), rows.Err()
}

func (g *guard) QueryRow(ctx context.Context, sql string, args ...any) pgx.Row {
	rows, _ := g.Query(ctx, sql, args...) //nolint:errcheck,rowserrcheck // 失敗は、Scan で返す
	return guardedRow{rows}
}

// note は、DB がこの試行を取り消したことを覚える。fn が別の error に替えても、飲み込んでも、やり直すためである。
func (g *guard) note(err error) {
	if g.stop == nil && undone(err) {
		g.stop = err
	}
}

// rewrites は、見た後の SQL を変える引数か、一度に何文も送れる単純プロトコルの指定かを返す。
func rewrites(arg any) bool {
	switch arg := arg.(type) {
	case pgx.NamedArgs, pgx.StrictNamedArgs:
		return false // 名前を番号に替えるだけである
	case pgx.QueryExecMode:
		return arg == pgx.QueryExecModeSimpleProtocol
	}
	_, ok := arg.(pgx.QueryRewriter)
	return ok
}

type guardedRows struct {
	pgx.Rows
	guard *guard
}

func (r guardedRows) Next() bool {
	defer func() { r.guard.note(r.Err()) }()
	return r.Rows.Next()
}

func (r guardedRows) Close() {
	r.Rows.Close()
	r.guard.note(r.Err())
}

// Conn は、接続を渡さない。
func (r guardedRows) Conn() *pgx.Conn { return nil }

type guardedRow struct{ rows pgx.Rows }

func (r guardedRow) Scan(dest ...any) error {
	_, err := pgx.CollectOneRow(r.rows, func(row pgx.CollectableRow) (struct{}, error) { return struct{}{}, row.Scan(dest...) })
	return err
}

// stopped は、送らなかった文の結果である。
type stopped struct {
	pgx.Rows
	err error
}

func (s stopped) Next() bool                    { return false }
func (s stopped) Close()                        {}
func (s stopped) Err() error                    { return s.err }
func (s stopped) CommandTag() pgconn.CommandTag { return pgconn.CommandTag{} }
