package repository_test

import (
	"context"
	"os"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/api/internal/lending/loan/repository/builders"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/integrationtest"
)

const (
	loanA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"
	userA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"
	bookA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"
)

var errNotLocal = errors.Define(errors.ErrInvalidInput, "dsn_not_local", "DSN に、手元の一時の DB を指定する")

var suite integrationtest.Suite

// TestMain は、DSN の指す DB に、資料のスキーマを作る。見本の実行は手元で行い、共通の検査ではコンパイルと lint だけを見る。
func TestMain(m *testing.M) {
	pool, err := open(context.Background(), os.Getenv("DSN"))
	if err != nil {
		os.Stderr.WriteString("DB を準備できない: " + err.Error() + "\n") //nolint:errcheck // 直後に終わる
		os.Exit(1)
	}
	suite, builders.Pool = integrationtest.New(pool, pool), pool
	os.Exit(m.Run())
}

func open(ctx context.Context, dsn string) (*pgxpool.Pool, error) {
	config, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		return nil, err
	}
	if dsn == "" || config.ConnConfig.Host != "127.0.0.1" { // スキーマを作り直すので、手元の一時の DB だけを相手にする
		return nil, errNotLocal
	}
	config.AfterConnect = func(_ context.Context, conn *pgx.Conn) error {
		conn.TypeMap().RegisterType(&pgtype.Type{Name: "timestamptz", OID: pgtype.TimestamptzOID, Codec: &pgtype.TimestamptzCodec{ScanLocation: time.UTC}})
		return nil
	}
	pool, err := pgxpool.NewWithConfig(ctx, config)
	if err != nil {
		return nil, err
	}
	schema, err := os.ReadFile("../../../../../db/migrations/1.sql")
	if err != nil {
		return nil, err
	}
	_, err = pool.Exec(ctx, "DROP SCHEMA public CASCADE; CREATE SCHEMA public; "+string(schema))
	return pool, err
}
