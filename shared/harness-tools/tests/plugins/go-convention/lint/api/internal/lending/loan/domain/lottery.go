package domain

import (
	"crypto/rand"        // lint: 乱数を引かない
	mrand "math/rand/v2" // lint: 乱数を引かない
)

// Winner は、当選する番号である。
func Winner(count int) int {
	return mrand.IntN(count)
}

// Ticket は、抽選のチケットの番号である。
func Ticket() string {
	return rand.Text()
}
