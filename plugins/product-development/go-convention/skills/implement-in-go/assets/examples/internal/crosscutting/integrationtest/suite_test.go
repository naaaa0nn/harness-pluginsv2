package integrationtest_test

import (
	"os"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/integrationtest"
)

var suite *integrationtest.Suite

func TestMain(m *testing.M) {
	os.Exit(integrationtest.Main(m, func(s *integrationtest.Suite) { suite = s }))
}

// TestSuiteNewDatabase は、前のテストがどう汚しても、次のテストが元の状態の DB を受け取ることを確かめる。
//
//nolint:paralleltest // 返した DB を次のテストが受け取ることを見る
func TestSuiteNewDatabase(t *testing.T) {
	const member = "INSERT INTO member VALUES ('018f0000-0000-7000-8000-000000000001')"
	tests := []struct {
		id          string
		name        string
		description string
		dirty       string
		wantReused  bool
	}{
		{
			id: "f3a001", name: "行を書いただけなら、消して使い回す",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、利用者の行を書いて DB を返す\nThen: 次のテストは、同じ DB を受け取る\n  And: 利用者の行は無い",
			dirty:       member, wantReused: true,
		},
		{
			id: "f3a002", name: "何も書かなければ、使い回す",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、何も書かずに DB を返す\nThen: 次のテストは、同じ DB を受け取る\n  And: 利用者の行は無い",
			dirty:       "SELECT 1", wantReused: true,
		},
		{
			id: "f3a003", name: "テーブルを足したら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、テーブルを足して、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "CREATE TABLE extra (n int)", wantReused: false,
		},
		{
			id: "f3a004", name: "列を足したら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、列を足して、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "ALTER TABLE member ADD COLUMN extra int", wantReused: false,
		},
		{
			id: "f3a005", name: "制約を外したら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、制約を外して、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "ALTER TABLE loan DROP CONSTRAINT loan_pkey CASCADE", wantReused: false,
		},
		{
			id: "f3a006", name: "索引を足したら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、索引を足して、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "CREATE INDEX extra ON loan (status)", wantReused: false,
		},
		{
			id: "f3a007", name: "権限を変えたら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、権限を変えて、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "GRANT DELETE ON member TO library_app", wantReused: false,
		},
		{
			id: "f3a008", name: "シーケンスを足したら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、シーケンスを足して、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "CREATE SEQUENCE extra", wantReused: false,
		},
		{
			id: "f3a009", name: "関数を足したら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、関数を足して、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "CREATE FUNCTION extra() RETURNS int LANGUAGE sql AS 'SELECT 1'", wantReused: false,
		},
		{
			id: "f3a010", name: "ビューを足したら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、ビューを足して、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "CREATE VIEW extra AS SELECT 1 AS n", wantReused: false,
		},
		{
			id: "f3a011", name: "既定値を変えたら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、既定値を変えて、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "ALTER TABLE loan ALTER COLUMN status SET DEFAULT 'x'", wantReused: false,
		},
		{
			id: "f3a012", name: "型を足したら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、型を足して、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "CREATE TYPE extra AS ENUM ('a')", wantReused: false,
		},
		{
			id: "f3a013", name: "DB の設定を変えたら、捨てる",
			description: "Given: マイグレーションを終えた DB\nWhen: 前のテストが、DB の設定を変えて、DB を返す\nThen: 次のテストは、複製し直した DB を受け取る",
			dirty:       "DO $$ BEGIN EXECUTE format('ALTER DATABASE %I SET work_mem = ''1MB''', current_database()); END $$", wantReused: false,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			var before, after string
			require.True(t, t.Run("汚す", func(t *testing.T) {
				db := suite.NewDatabase(t)
				require.NoError(t, db.Reader.QueryRow(t.Context(), "SELECT current_database()").Scan(&before))
				_, err := db.Reader.Exec(t.Context(), tt.dirty)
				require.NoError(t, err)
			}))

			db := suite.NewDatabase(t)

			var members int
			require.NoError(t, db.Reader.QueryRow(t.Context(), "SELECT current_database(), (SELECT count(*) FROM member)").Scan(&after, &members))
			assert.Zero(t, members)
			assert.Equal(t, tt.wantReused, before == after)
		})
	}
}
