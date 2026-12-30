// Package shelf は、集約の外の封じた値の見本である。
package shelf

type Kind struct{ v string }

var (
	KindOpen   = Kind{"open"}
	KindClosed = Kind{"closed"}
)
