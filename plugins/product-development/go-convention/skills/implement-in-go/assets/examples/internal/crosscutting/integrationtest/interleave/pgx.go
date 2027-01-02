package interleave

import (
	"context"
	"strings"
	"testing"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
)

// database は、試す操作の pool と、ロック待ちを見る別の接続である。
// pgx に依存するのは、このファイルだけである。別のドライバなら、送る直前に stop を、断られた時に failed を呼ぶ層をここに書く。
type database struct {
	pool     *pgxpool.Pool
	observer *pgxpool.Conn
}

// PostgreSQL は、待ち始めてから deadlock_timeout の後に待ちの輪を調べ、見つけた側を取り消す。
// 輪の無いうちに検査を終えさせてから次へ進めると、取り消されるのは、最後に輪を閉じた操作にそろう。
const (
	checksDeadlock = `DO $$ BEGIN EXECUTE format('ALTER DATABASE %I SET deadlock_timeout = ''5ms''', current_database()); END $$`
	resetsDeadlock = `DO $$ BEGIN EXECUTE format('ALTER DATABASE %I RESET deadlock_timeout', current_database()); END $$`
	blockingPIDs   = `SELECT CASE WHEN EXISTS (
  SELECT FROM pg_locks WHERE pid = $1 AND NOT granted AND waitstart < clock_timestamp() - interval '50 milliseconds'
) THEN pg_blocking_pids($1) ELSE '{}' END`
)

// open は、db のアプリの pool と同じ設定で、SQL を送る前に止まる pool を作る。
func open(t *testing.T, ctx context.Context, db integrationtest.Database) *database {
	t.Helper()
	_, err := db.Reader.Exec(ctx, checksDeadlock) // この後につなぐ接続から効く
	require.NoError(t, err)
	config := db.Client().Config()
	require.Nil(t, config.ConnConfig.Tracer, "pool に別の tracer がある")
	config.ConnConfig.Tracer = tracer{}
	config.ShouldPing = func(context.Context, pgxpool.ShouldPingParams) bool { return false } // 経過時間で SQL の数を変えない
	pool, err := pgxpool.NewWithConfig(ctx, config)
	require.NoError(t, err)
	observer, err := db.Reader.Acquire(ctx)
	if err != nil {
		pool.Close()
	}
	require.NoError(t, err)
	return &database{pool: pool, observer: observer}
}

func (d *database) close(t *testing.T) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.WithoutCancel(t.Context()), limit)
	defer cancel()
	_, err := d.observer.Exec(ctx, resetsDeadlock)
	d.observer.Release()
	integrationtest.ClosePool(t, d.pool)
	require.NoError(t, err)
}

func (d *database) connections() int { return int(d.pool.Config().MaxConns) }

// blocking は、pid の接続を待たせている接続の PID を返す。待ち始めたばかりなら、まだ返さない。
func (d *database) blocking(ctx context.Context, pid uint32) ([]uint32, error) {
	var pids []int32
	err := d.observer.QueryRow(ctx, blockingPIDs, int32(pid)).Scan(&pids)
	blocking := make([]uint32, len(pids))
	for i, p := range pids {
		blocking[i] = uint32(p)
	}
	return blocking, err
}

// terminate は、pid の接続を切り、終わるまで待つ。
func (d *database) terminate(ctx context.Context, pid uint32) (closed bool, err error) {
	err = d.observer.QueryRow(ctx, "SELECT pg_terminate_backend($1, 5000)", int32(pid)).Scan(&closed)
	return closed, err
}

// Pool は、試す操作を組み立てる pool である。前提の準備と結果の確認には使わない。
func (r *Race) Pool() *pgxpool.Pool { return r.db.pool }

// tracer は、SQL を送る前に、操作を止める。
type tracer struct{}

func (tracer) TraceQueryStart(ctx context.Context, conn *pgx.Conn, data pgx.TraceQueryStartData) context.Context {
	stop(ctx, conn.PgConn().PID(), data.SQL)
	return ctx
}

func (tracer) TraceQueryEnd(ctx context.Context, _ *pgx.Conn, data pgx.TraceQueryEndData) {
	refused(ctx, data.Err)
}

func (tracer) TraceBatchStart(ctx context.Context, conn *pgx.Conn, data pgx.TraceBatchStartData) context.Context {
	var sql strings.Builder
	for _, query := range data.Batch.QueuedQueries {
		sql.WriteString(query.SQL + "\n")
	}
	stop(ctx, conn.PgConn().PID(), sql.String())
	return ctx
}

func (tracer) TraceBatchQuery(context.Context, *pgx.Conn, pgx.TraceBatchQueryData) {}

func (tracer) TraceBatchEnd(ctx context.Context, _ *pgx.Conn, data pgx.TraceBatchEndData) {
	refused(ctx, data.Err)
}

func (tracer) TraceCopyFromStart(ctx context.Context, conn *pgx.Conn, data pgx.TraceCopyFromStartData) context.Context {
	stop(ctx, conn.PgConn().PID(), "COPY "+data.TableName.Sanitize())
	return ctx
}

func (tracer) TraceCopyFromEnd(ctx context.Context, _ *pgx.Conn, data pgx.TraceCopyFromEndData) {
	refused(ctx, data.Err)
}

func refused(ctx context.Context, err error) {
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok {
		failed(ctx, pgErr.Code)
	}
}
