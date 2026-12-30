package repository_test

import (
	"context"
	"os"
	"testing"

	"example.com/library/api/internal/lending/loan/repository/builders"
	"example.com/library/internal/crosscutting/integrationtest"
)

const (
	loanA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"
	userA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"
	bookA = "0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"
)

var suite integrationtest.Suite

// TestMain は、DSN の指す DB に、資料のスキーマを作る。見本の実行は手元で行い、共通の検査ではコンパイルと lint だけを見る。
func TestMain(m *testing.M) {
	pool, err := integrationtest.OpenSampleDatabase(context.Background(), os.Getenv("DSN"), "../../../../../db/migrations", "sample_repository")
	if err != nil {
		os.Stderr.WriteString("DB を準備できない: " + err.Error() + "\n") //nolint:errcheck // 直後に終わる
		os.Exit(1)
	}
	suite, builders.Pool = integrationtest.New(pool, pool), pool
	code := m.Run()
	pool.Close()
	os.Exit(code)
}
