// Package dto は、応答への変換なら、封じた値を分けてよいことの見本である。漏れは止める。
package dto

import domain "example.com/library/lending/domain/loan"

func label(s domain.Status) string {
	switch s {
	case domain.StatusOnLoan:
		return "貸出中"
	case domain.StatusReturned:
		return "返却済み"
	default:
		return ""
	}
}

func partial(s domain.Status) string {
	switch s { // 指摘: StatusReturned
	case domain.StatusOnLoan:
		return "貸出中"
	default:
		return ""
	}
}
