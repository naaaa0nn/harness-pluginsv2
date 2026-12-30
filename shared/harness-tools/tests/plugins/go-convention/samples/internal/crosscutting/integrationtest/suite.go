// Package integrationtest は、テストが使う DB を渡す。
package integrationtest

import (
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/stretchr/testify/require"
)

type Database struct{ pool *pgxpool.Pool }

func (d Database) Client() *pgxpool.Pool { return d.pool }

type Suite struct {
	Database Database
	Reader   *pgxpool.Pool
}

func New(pool, reader *pgxpool.Pool) Suite {
	return Suite{Database: Database{pool: pool}, Reader: reader}
}

// Run は、全テーブルを空にする。
func (s Suite) Run(t *testing.T) {
	t.Helper()
	_, err := s.Database.pool.Exec(t.Context(), "TRUNCATE users, loan, loan_overdue, loan_return, active_loan RESTART IDENTITY CASCADE")
	require.NoError(t, err)
}
