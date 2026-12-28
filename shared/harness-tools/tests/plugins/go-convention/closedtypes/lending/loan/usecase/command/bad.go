// Package command は、usecase が集約の状態を見て可否を決める書き方と、しない書き方の見本である。
package command

import (
	"errors"

	"example.com/library/lending/loan/domain"
)

func judgeByType(l domain.Loan) error {
	switch l.(type) { // 指摘: usecase が集約の domain.Loan を見分けている
	case domain.OnLoan:
		return nil
	case domain.Returned:
		return errors.New("返却済み")
	default:
		return errors.New("知らない貸出")
	}
}

func judgeByAssertion(l domain.Loan) error {
	if _, returned := l.(domain.Returned); returned { // 指摘: usecase が集約の domain.Loan を見分けている
		return errors.New("返却済み")
	}
	return nil
}

func judgeByValue(l domain.Loan) error {
	if l.Status() == domain.StatusReturned { // 指摘: usecase が集約の domain.Status を見分けている
		return errors.New("返却済み")
	}
	if domain.StatusOnLoan != l.Status() { // 指摘: usecase が集約の domain.Status を見分けている
		return errors.New("貸出中でない")
	}
	return nil
}

func judgeBySwitch(l domain.Loan) error {
	switch l.Status() { // 指摘: usecase が集約の domain.Status を見分けている
	case domain.StatusOnLoan:
		return nil
	case domain.StatusReturned:
		return errors.New("返却済み")
	default:
		return errors.New("知らない状態")
	}
}

func discard(l domain.Loan) error {
	l.Extend()            // 指摘: Extend の結果を捨てている
	next, _ := l.Extend() // 指摘: Extend の結果を捨てている
	_, err := l.Return()  // 指摘: Return の結果を捨てている
	_ = next
	return err
}
