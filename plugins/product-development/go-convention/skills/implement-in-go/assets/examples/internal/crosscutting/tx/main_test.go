package tx_test

import (
	"os"
	"testing"

	"example.com/library/internal/crosscutting/integrationtest"
)

var adminURL string

func TestMain(m *testing.M) {
	os.Exit(integrationtest.Main(m, func(s integrationtest.Suite) { adminURL = s.AdminURL }))
}
