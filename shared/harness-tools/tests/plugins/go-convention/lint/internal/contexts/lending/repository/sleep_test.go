package repository_test

import (
	"testing"
	"time"
)

func TestWaitByTime(t *testing.T) { // lint: missing the call to method parallel
	time.Sleep(time.Second) // lint: テストの順序は同期点で決める
}
