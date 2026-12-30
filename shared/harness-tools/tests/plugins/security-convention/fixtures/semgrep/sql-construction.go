package fixture

import (
	"context"
	"database/sql"
	"fmt"
	"strings"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

func databaseSQL(ctx context.Context, db *sql.DB, id, order string) {
	// ruleid: go-postgresql-dynamic-sql
	db.Query("SELECT name FROM profiles WHERE id = " + id)

	query := fmt.Sprintf("SELECT name FROM profiles ORDER BY %s", order)
	// ruleid: go-postgresql-dynamic-sql
	db.QueryContext(ctx, query)

	// ok: go-postgresql-dynamic-sql
	db.QueryContext(ctx, "SELECT name FROM profiles WHERE id = $1", id)

	query = "SELECT name FROM profiles ORDER BY name ASC"
	if order == "recent" {
		query = "SELECT name FROM profiles ORDER BY created_at DESC"
	}
	// ok: go-postgresql-dynamic-sql
	db.QueryContext(ctx, query)

	// todoruleid: go-postgresql-dynamic-sql
	db.Query(strings.Join([]string{"SELECT name FROM profiles ORDER BY ", order}, ""))
}

func postgres(ctx context.Context, tx pgx.Tx, pool *pgxpool.Pool, batch *pgx.Batch, id, field string) {
	query := "SELECT " + field + " FROM profiles WHERE id = $1"
	// ruleid: go-postgresql-dynamic-sql
	tx.QueryRow(ctx, query, id)
	// ruleid: go-postgresql-dynamic-sql
	pool.Exec(ctx, fmt.Sprintf("UPDATE profiles SET %s = $1 WHERE id = $2", field), "sample", id)
	// ruleid: go-postgresql-dynamic-sql
	batch.Queue("SELECT name FROM profiles ORDER BY " + field)
	// ok: go-postgresql-dynamic-sql
	batch.Queue("SELECT name FROM profiles WHERE id = $1", id)
}
