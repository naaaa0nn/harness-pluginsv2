// Package builders は、テストの前提を作る。
package builders

import (
	"time"
	"uuid"
)

// NewID は、テストの識別子を返す。
func NewID() uuid.UUID { return uuid.NewV7() }

// Yesterday は、テストの時刻を返す。
func Yesterday() time.Time { return time.Now().AddDate(0, 0, -1) }
