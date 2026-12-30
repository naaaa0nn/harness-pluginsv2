package repository

import (
	"context"

	db "github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// Direct は、tx を通さずにトランザクションを始める。
type Direct struct {
	pool *pgxpool.Pool
	conn *db.Conn
	tx   db.Tx
}

// Begin は、始め方ごとの違反を並べる。
func (d Direct) Begin(ctx context.Context) error {
	fn := func(db.Tx) error { return nil }
	if _, err := d.pool.Begin(ctx); err != nil { // lint: トランザクションは usecase が
		return err
	}
	if _, err := d.pool.BeginTx(ctx, db.TxOptions{}); err != nil { // lint: トランザクションは usecase が
		return err
	}
	if _, err := d.conn.Begin(ctx); err != nil { // lint: トランザクションは usecase が
		return err
	}
	if _, err := d.tx.Begin(ctx); err != nil { // lint: トランザクションは usecase が
		return err
	}
	if err := db.BeginFunc(ctx, d.pool, fn); err != nil { // lint: トランザクションは usecase が
		return err
	}
	return db.BeginTxFunc(ctx, d.conn, db.TxOptions{}, fn) // lint: トランザクションは usecase が
}

// Given は、受け取ったトランザクションで読む。
func (d Direct) Given(ctx context.Context) error {
	_, err := d.tx.Exec(ctx, "SELECT 1")
	return err
}
