// Package dbassert は、変えないと決めたテーブルを比べる。
package dbassert

import (
	"slices"
	"testing"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"
)

func RowDigestsExcept(t *testing.T, pool *pgxpool.Pool, except ...string) map[string]string {
	t.Helper()
	ctx := t.Context()
	rows, err := pool.Query(ctx, "SELECT tablename::text FROM pg_tables WHERE schemaname = current_schema() ORDER BY 1")
	require.NoError(t, err)
	names, err := pgx.CollectRows(rows, pgx.RowTo[string])
	require.NoError(t, err)
	digests := map[string]string{}
	for _, name := range names {
		if slices.Contains(except, name) {
			continue
		}
		var digest string
		query := "SELECT md5(coalesce(string_agg(x::text, chr(10) ORDER BY x::text), '')) FROM " + pgx.Identifier{name}.Sanitize() + " x"
		require.NoError(t, pool.QueryRow(ctx, query).Scan(&digest))
		digests[name] = digest
	}
	return digests
}
