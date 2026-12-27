// Package genesis は、名前に gen を含む、手書きのコードである。
package genesis

import (
	"encoding/json" // lint: encoding/json/v2 を使う
	"uuid"
)

// Boom は、手書きのコードが検査から外れないことを確かめる。
func Boom() { panic("止まる") } // lint: panic を書かない

// ID は、発行を差し替えられない。
func ID() uuid.UUID { return uuid.NewV7() } // lint: idgen.Generator

// Parse は、受け取った識別子を読む。
func Parse(s string) (uuid.UUID, error) { return uuid.Parse(s) }

// Valid は、v1 の JSON を使う。
func Valid(b []byte) bool { return json.Valid(b) }
