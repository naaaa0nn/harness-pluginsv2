package integrationtest

import (
	"context"
	"os"
	"path/filepath"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/internal/crosscutting/errors"
)

var errNotLocal = errors.Define(errors.ErrInvalidInput, "dsn_not_local", "DSN に、手元の一時の DB を指定する")

// OpenSampleDatabase は、資料の見本を検査するために、使い捨て DB に package 固有のスキーマを作る。
func OpenSampleDatabase(ctx context.Context, dsn, migrationsDir, namespace string) (*pgxpool.Pool, error) {
	config, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		return nil, err
	}
	if dsn == "" || config.ConnConfig.Host != "127.0.0.1" { // スキーマを作り直すので、手元の一時の DB だけを相手にする
		return nil, errNotLocal
	}
	config.MaxConns = max(config.MaxConns, 3)
	config.ConnConfig.RuntimeParams["search_path"] = namespace
	config.AfterConnect = func(_ context.Context, conn *pgx.Conn) error {
		conn.TypeMap().RegisterType(&pgtype.Type{Name: "timestamptz", OID: pgtype.TimestamptzOID, Codec: &pgtype.TimestamptzCodec{ScanLocation: time.UTC}})
		return nil
	}
	pool, err := pgxpool.NewWithConfig(ctx, config)
	if err != nil {
		return nil, err
	}
	schemaName := pgx.Identifier{namespace}.Sanitize()
	if _, err := pool.Exec(ctx, "DROP SCHEMA IF EXISTS "+schemaName+" CASCADE; CREATE SCHEMA "+schemaName); err != nil {
		pool.Close()
		return nil, err
	}
	migrations, err := filepath.Glob(filepath.Join(migrationsDir, "*.sql"))
	if err != nil || len(migrations) == 0 {
		pool.Close()
		return nil, errors.ErrInternal
	}
	for _, path := range migrations {
		schema, err := os.ReadFile(path)
		if err == nil {
			_, err = pool.Exec(ctx, string(schema))
		}
		if err != nil {
			pool.Close()
			return nil, err
		}
	}
	return pool, nil
}
