// Package event は、二つ以上の集約が読む業務イベントの見本である。
package event

type ReturnedEvent struct{ ID string }

// Extended は、名前が Event で終わらない業務イベントである。
type Extended struct{ ID string }

func (e ReturnedEvent) Copy() string { return e.ID }
