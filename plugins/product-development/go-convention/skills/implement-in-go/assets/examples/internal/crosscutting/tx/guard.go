package tx

import (
	"context"
	"slices"
	"strings"
	"unicode"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// controls は、トランザクションを始める、終わらせる、分ける文かを、最初の語で返す。
func controls(sql string) bool {
	word, rest := firstWord(sql)
	switch word {
	case "begin", "start", "commit", "end", "abort", "rollback", "savepoint", "release":
		return true
	case "prepare":
		word, _ = firstWord(rest)
		return word == "transaction"
	}
	return false
}

// firstWord は、空白、空の文、コメントを飛ばした直後の語を小文字で返し、その後ろも返す。ブロックコメントは入れ子になる。
func firstWord(sql string) (word, rest string) {
	for depth := 0; sql != ""; {
		switch {
		case strings.HasPrefix(sql, "/*"):
			depth++
			sql = sql[2:]
		case depth > 0 && strings.HasPrefix(sql, "*/"):
			depth--
			sql = sql[2:]
		case depth > 0, strings.IndexByte(" \t\n\v\f\r;", sql[0]) >= 0:
			sql = sql[1:]
		case strings.HasPrefix(sql, "--"):
			sql = strings.TrimLeftFunc(sql, func(r rune) bool { return r != '\n' && r != '\r' })
		default:
			rest = strings.TrimLeftFunc(sql, func(r rune) bool { return r == '_' || unicode.IsLetter(r) || unicode.IsDigit(r) })
			return strings.ToLower(strings.TrimSuffix(sql, rest)), rest
		}
	}
	return "", ""
}

// guard は、fn が DB に触れる唯一の出入口である。Exec と QueryRow も Query を通す。
// Query は、引数が無くても拡張プロトコルで送るので、一度に一文しか送れない。
type guard struct {
	conn  *pgx.Conn
	level string
	stop  error // もう何も送らない理由。最初の失敗か、送らせなかったこと
}

func (g *guard) Isolation() string { return g.level }

func (g *guard) Query(ctx context.Context, sql string, args ...any) (pgx.Rows, error) {
	if g.stop == nil && (controls(sql) || slices.ContainsFunc(args, rewrites)) {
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

// note は、最初の失敗を覚える。DB に届く前の失敗では、DB は取り消さないので、飲み込んだ時に残りを確定させないためである。
func (g *guard) note(err error) {
	if g.stop == nil {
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
	if r.Rows.Next() {
		return true
	}
	r.guard.note(r.Err())
	return false
}

func (r guardedRows) Close() {
	r.Rows.Close()
	r.guard.note(r.Err())
}

func (r guardedRows) Scan(dest ...any) error {
	err := r.Rows.Scan(dest...)
	r.guard.note(err)
	return err
}

func (r guardedRows) Values() ([]any, error) {
	values, err := r.Rows.Values()
	r.guard.note(err)
	return values, err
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
