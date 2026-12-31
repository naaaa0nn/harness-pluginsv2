package repository_test

import (
	"os"
	"testing"

	"example.com/library/api/internal/lending/item/repository/builders"
	"example.com/library/internal/crosscutting/integrationtest"
)

var suite integrationtest.Suite

func TestMain(m *testing.M) {
	os.Exit(integrationtest.Main(m, func(s integrationtest.Suite) { suite, builders.DB = s, s }))
}
