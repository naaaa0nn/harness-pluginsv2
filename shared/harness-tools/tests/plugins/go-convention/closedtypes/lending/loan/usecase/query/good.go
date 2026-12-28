// Package query は、読むための変換なら、sum type を分けてよいことの見本である。
package query

import (
	"errors"

	"example.com/library/lending/loan/domain/vo"
)

func label(d vo.Due) (string, error) {
	switch d.(type) {
	case vo.DueOn:
		return "期限内", nil
	case vo.Overdue:
		return "延滞", nil
	default:
		return "", errors.New("知らない期限")
	}
}

func open(s vo.Shelf) bool { return s == vo.ShelfOpen }
