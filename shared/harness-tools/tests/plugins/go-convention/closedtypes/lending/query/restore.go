// Package query は、保存値から値を復元する所の見本である。
package query

import (
	"fmt"

	"example.com/library/crosscutting/errors"
	"example.com/library/lending/domain/loan/vo"
)

func Good(n int) (vo.Count, error) {
	count, err := vo.NewCount(n)
	if err != nil {
		return vo.Count{}, errors.Stored(err, "count")
	}
	if _, err := vo.NewCount(n + 1); err != nil {
		return vo.Count{}, fmt.Errorf("%w", errors.Stored(err, "next"))
	}
	return count, nil
}

// GoodRelay は、そのまま返す非公開の関数の失敗を、呼んだ所で通す。
func GoodRelay(n int) (vo.Count, error) {
	count, err := restore(n)
	if err != nil {
		return vo.Count{}, errors.Stored(err, "count")
	}
	return count, nil
}

func restore(n int) (vo.Count, error) {
	if n > 9 {
		return vo.NewCount(9)
	}
	return vo.NewCount(n)
}

func Returned(n int) (vo.Count, error) {
	return vo.NewCount(n) // 指摘: errors.Stored に通していない
}

func Relayed(n int) (vo.Count, error) {
	return restore(n) // 指摘: errors.Stored に通していない
}

func Raw(n int) (vo.Count, error) {
	count, err := vo.NewCount(n) // 指摘: errors.Stored に通していない
	if err != nil {
		return vo.Count{}, err
	}
	return count, nil
}

func Wrapped(n int) (vo.Count, error) {
	count, err := vo.NewCount(n) // 指摘: errors.Stored に通していない
	if err != nil {
		return vo.Count{}, fmt.Errorf("count: %w", err)
	}
	return count, nil
}

func Sometimes(n int) (vo.Count, error) {
	count, err := vo.NewCount(n) // 指摘: errors.Stored に通していない
	if err != nil {
		if n == -1 {
			return vo.Count{}, err
		}
		return vo.Count{}, errors.Stored(err, "count")
	}
	return count, nil
}

func Dropped(n int) vo.Count {
	count, _ := vo.NewCount(n) // 指摘: errors.Stored に通していない
	return count
}

func skipped(ns []int) []vo.Count {
	var counts []vo.Count
	for _, n := range ns {
		count, err := vo.NewCount(n) // 指摘: errors.Stored に通していない
		if err != nil {
			continue
		}
		counts = append(counts, count)
	}
	return counts
}

var _ = skipped
