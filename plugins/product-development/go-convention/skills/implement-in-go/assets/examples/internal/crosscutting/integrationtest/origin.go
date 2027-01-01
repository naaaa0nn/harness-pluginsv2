package integrationtest

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// origin は、マイグレーションを終えた直後の状態である。使い回す DB がここに戻ったかを比べる。
type origin struct {
	schema string
	seeded map[string]bool // マイグレーションが行を入れたテーブル
}

const (
	// 表、列、型、制約、関数、トリガー、DB の設定と、シーケンスの値。TRUNCATE で変わる値は含めない。
	schemaQuery = `SELECT md5(concat_ws('|',
  (SELECT string_agg(concat_ws(',', oid, relname, relrowsecurity, relacl), ';' ORDER BY oid) FROM pg_class WHERE oid >= 16384 AND relnamespace <> 'pg_toast'::regnamespace),
  (SELECT string_agg(concat_ws(',', attrelid, attname, atttypid, attnotnull, atthasdef), ';' ORDER BY attrelid, attnum) FROM pg_attribute WHERE attrelid >= 16384 AND attnum > 0),
  (SELECT string_agg(concat_ws(',', oid, xmin), ';' ORDER BY oid) FROM pg_constraint WHERE oid >= 16384),
  (SELECT string_agg(concat_ws(',', oid, xmin), ';' ORDER BY oid) FROM pg_proc WHERE oid >= 16384),
  (SELECT string_agg(concat_ws(',', oid, typname), ';' ORDER BY oid) FROM pg_type WHERE oid >= 16384),
  (SELECT string_agg(concat_ws(',', oid, enumlabel), ';' ORDER BY oid) FROM pg_enum),
  (SELECT string_agg(concat_ws(',', setrole, setconfig), ';' ORDER BY setrole) FROM pg_db_role_setting WHERE setdatabase = (SELECT oid FROM pg_database WHERE datname = current_database())),
  (SELECT string_agg(concat_ws(',', oid, tgenabled), ';' ORDER BY oid) FROM pg_trigger WHERE oid >= 16384),
  (SELECT string_agg(concat_ws(',', schemaname, sequencename, last_value), ';' ORDER BY schemaname, sequencename) FROM pg_sequences)))`
	// 書いた行の数は、接続が終わる時に統計へ反映される。ロールバックした行も数える。
	writtenQuery = `SELECT format('%I.%I', schemaname, relname) FROM pg_stat_user_tables WHERE n_tup_ins + n_tup_upd + n_tup_del > 0`
	othersQuery  = `SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND pid <> pg_backend_pid() AND backend_type = 'client backend'`
)

func readOrigin(ctx context.Context, pool *pgxpool.Pool) (origin, error) {
	o := origin{seeded: map[string]bool{}}
	rows, err := pool.Query(ctx, "SELECT format('%I.%I', schemaname, tablename) FROM pg_tables WHERE schemaname NOT IN ('pg_catalog', 'information_schema')")
	if err != nil {
		return origin{}, err
	}
	tables, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil {
		return origin{}, err
	}
	for _, table := range tables {
		var filled bool
		if err := pool.QueryRow(ctx, "SELECT EXISTS (SELECT 1 FROM "+table+")").Scan(&filled); err != nil {
			return origin{}, err
		}
		if filled {
			o.seeded[table] = true
		}
	}
	return o, pool.QueryRow(ctx, schemaQuery).Scan(&o.schema)
}

// restore は、前のテストが書いた行を消す。元に戻ったと確かめられなければ error を返す。
func (o origin) restore(ctx context.Context, pool *pgxpool.Pool) error {
	conn, err := pool.Acquire(ctx)
	if err != nil {
		return err
	}
	defer conn.Release()
	if err := waitAlone(ctx, conn); err != nil {
		return err
	}
	rows, err := conn.Query(ctx, writtenQuery)
	if err != nil {
		return err
	}
	written, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil {
		return err
	}
	for _, table := range written {
		if o.seeded[table] {
			return fmt.Errorf("初期データのある %s に書いた", table)
		}
	}
	if len(written) > 0 {
		if _, err := conn.Exec(ctx, "TRUNCATE "+strings.Join(written, ", ")+" RESTART IDENTITY CASCADE"); err != nil {
			return err
		}
	}
	for table := range o.seeded { // CASCADE が初期データまで消していないか
		var filled bool
		if err := conn.QueryRow(ctx, "SELECT EXISTS (SELECT 1 FROM "+table+")").Scan(&filled); err != nil {
			return err
		}
		if !filled {
			return fmt.Errorf("%s の初期データが消えた", table)
		}
	}
	var schema string
	if err := conn.QueryRow(ctx, schemaQuery).Scan(&schema); err != nil {
		return err
	}
	if schema != o.schema {
		return fmt.Errorf("スキーマ、DB の設定、シーケンスのどれかが変わった")
	}
	_, err = conn.Exec(ctx, "SELECT pg_stat_reset()")
	return err
}

// waitAlone は、前のテストの接続が終わるのを待つ。残っていれば、まだ書く恐れがある。
func waitAlone(ctx context.Context, conn *pgxpool.Conn) error {
	limit := time.After(2 * time.Second)
	poll := time.NewTicker(5 * time.Millisecond)
	defer poll.Stop()
	for {
		var others int
		if err := conn.QueryRow(ctx, othersQuery).Scan(&others); err != nil {
			return err
		}
		if others == 0 {
			return nil
		}
		select {
		case <-limit:
			return fmt.Errorf("前のテストの接続が %d 本残っている", others)
		case <-poll.C:
		}
	}
}
