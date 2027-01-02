package lending_test

import (
	"testing"

	"example.com/library/lending"
)

func openLending(t *testing.T) *lending.Service {
	t.Helper()
	return lending.New()
}
