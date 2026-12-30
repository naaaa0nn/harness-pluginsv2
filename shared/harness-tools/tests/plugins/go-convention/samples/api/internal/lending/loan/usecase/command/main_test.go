package command_test

import (
	"context"
	"os"
	"testing"

	"example.com/library/internal/crosscutting/integrationtest"
)

var suite integrationtest.Suite

func TestMain(m *testing.M) {
	pool, err := integrationtest.OpenSampleDatabase(context.Background(), os.Getenv("DSN"), "../../../../../../db/migrations", "sample_command")
	if err != nil {
		os.Stderr.WriteString("DB を準備できない: " + err.Error() + "\n") //nolint:errcheck // 直後に終わる
		os.Exit(1)
	}
	suite = integrationtest.New(pool, pool)
	code := m.Run()
	pool.Close()
	os.Exit(code)
}
