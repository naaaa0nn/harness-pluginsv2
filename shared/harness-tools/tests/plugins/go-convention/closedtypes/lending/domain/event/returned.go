// Package event は、二つ以上の集約が読む業務イベントの見本である。
package event

type Returned struct{ ID string }

func (e Returned) Copy() string { return e.ID }
