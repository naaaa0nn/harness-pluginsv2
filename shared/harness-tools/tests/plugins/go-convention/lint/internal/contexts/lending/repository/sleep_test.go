package repository_test

import (
	"testing"
	"time"
)

func TestWaitByTime(t *testing.T) {
	time.Sleep(time.Second) // lint: テストの順序は同期点で決める
}
