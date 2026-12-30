// Package domain は、貸出の決まりを持つ。
package domain

import (
	"net/mail"
	"os" // lint: 値で受け取る
	"time"
)

// Period は、貸出の期間である。
type Period struct{ d time.Duration }

// Days は、日数から期間を作る。
func Days(n int) Period { return Period{time.Duration(n) * 24 * time.Hour} }

// Twice は、時間どうしを掛けている。
func (p Period) Twice(n time.Duration) time.Duration { return p.d * n * time.Hour } // lint: Multiplication of durations

// Extend は、コピーだけを書き換えている。
func (p Period) Extend(d time.Duration) {
	p.d += d // lint: suspicious assignment to a by-value method receiver
}

// Extended は、延ばした期間を返す。
func (p Period) Extended(d time.Duration) Period {
	p.d += d
	return p
}

// Limit は、環境から決まりを読んでいる。
func Limit() string { return os.Getenv("LIMIT") }

// Address は、宛先を読む。
func Address(s string) (*mail.Address, error) { return mail.ParseAddress(s) }
