// Package idgen は、識別子を発行する。
package idgen

import "uuid"

// NewID は、識別子を返す。
func NewID() uuid.UUID { return uuid.NewV7() }
