package domain_test

import (
	"errors"
	"os"
	"testing"
)

func TestMain(m *testing.M) { os.Exit(m.Run()) }

func TestUnclassified(t *testing.T) {
	if errors.New("テストだけの失敗") == nil {
		t.Fatal("失敗が無い")
	}
}
