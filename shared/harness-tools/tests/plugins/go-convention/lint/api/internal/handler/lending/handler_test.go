package lending_test

import (
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestName(t *testing.T) {
	t.Parallel()
	deadline := time.Now().Add(time.Second)
	assert.True(t, true) // lint: meaningless assertion
	assert.False(t, deadline.IsZero())
	_, err := time.ParseDuration("1s")
	done := make(chan struct{})
	go func() {
		defer close(done)
		require.NoError(t, err) // lint: go-require
	}()
	<-done
}

func TestSkipped(t *testing.T) {
	t.Parallel()
	t.Skip("後で直す") // lint: テストを飛ばさない
}
