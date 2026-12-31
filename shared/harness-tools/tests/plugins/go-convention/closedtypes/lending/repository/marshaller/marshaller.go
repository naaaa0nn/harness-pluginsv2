// Package marshaller は、保存する行への変換なら、集約の状態を分けてよいことの見本である。漏れは止める。
package marshaller

import (
	"errors"

	domain "example.com/library/lending/domain/loan"
)

func row(l domain.Loan) (string, error) {
	switch l.(type) {
	case domain.OnLoan:
		return "on_loan", nil
	case domain.Returned:
		return "returned", nil
	default:
		return "", errors.New("知らない貸出")
	}
}

func rowWithoutError(l domain.Loan) (string, error) {
	switch l.(type) {
	case domain.OnLoan:
		return "on_loan", nil
	case domain.Returned:
		return "returned", nil
	default: // 指摘: 成功として通している
		return "", nil
	}
}
