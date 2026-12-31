package rdb

import (
	"context"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/internal/crosscutting/errors"
)

// ErrMalformedURL は、接続先の設定を読めないことを表す。値には秘密が混ざるので、文面に出さない。
var ErrMalformedURL = errors.Define(errors.ErrInternal, "database_url_malformed", "DB の接続先の形式が不正")

// NewPool は、接続の設定をそろえた pool を作る。本番の run とテストが、同じものを使う。
func NewPool(ctx context.Context, url string) (*pgxpool.Pool, error) {
	config, err := pgxpool.ParseConfig(url)
	if err != nil {
		return nil, ErrMalformedURL
	}
	config.MaxConns = max(config.MaxConns, 4)
	config.AfterConnect = func(_ context.Context, conn *pgx.Conn) error {
		conn.TypeMap().RegisterType(&pgtype.Type{Name: "timestamptz", OID: pgtype.TimestamptzOID, Codec: &pgtype.TimestamptzCodec{ScanLocation: time.UTC}})
		return nil
	}
	pool, err := pgxpool.NewWithConfig(ctx, config)
	if err != nil {
		return nil, Translate(ctx, err, nil)
	}
	return pool, nil
}
