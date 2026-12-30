// Package handler は、要求の値なら、拒否をそのまま返すことの見本である。
package handler

import "example.com/library/lending/loan/domain/vo"

func Count(n int) (vo.Count, error) { return vo.NewCount(n) }
