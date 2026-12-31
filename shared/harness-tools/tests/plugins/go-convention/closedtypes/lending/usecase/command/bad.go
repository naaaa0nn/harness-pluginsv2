// Package command は、usecase が集約の状態を見て可否を決める書き方と、しない書き方の見本である。
package command

import (
	"context"
	"errors"

	domain "example.com/library/lending/domain/loan"
)

func judgeByType(l domain.Loan) error {
	switch l.(type) { // 指摘: usecase が集約の loan.Loan を見分けている
	case domain.OnLoan:
		return nil
	case domain.Returned:
		return errors.New("返却済み")
	default:
		return errors.New("知らない貸出")
	}
}

func judgeByAssertion(l domain.Loan) error {
	if _, returned := l.(domain.Returned); returned { // 指摘: usecase が集約の loan.Loan を見分けている
		return errors.New("返却済み")
	}
	return nil
}

func judgeByValue(l domain.Loan) error {
	if l.Status() == domain.StatusReturned { // 指摘: usecase が集約の loan.Status を見分けている
		return errors.New("返却済み")
	}
	if domain.StatusOnLoan != l.Status() { // 指摘: usecase が集約の loan.Status を見分けている
		return errors.New("貸出中でない")
	}
	return nil
}

func judgeByVariable(l domain.Loan) error {
	status := l.Status()
	if status == domain.StatusReturned { // 指摘: usecase が集約の loan.Status を見分けている
		return errors.New("返却済み")
	}
	return nil
}

func judgeByPort(ctx context.Context, r domain.Repository, id domain.LoanID) error {
	b, err := r.FindBorrower(ctx, id)
	if err != nil {
		return err
	}
	if b.Rank() == domain.StatusOnLoan { // 指摘: usecase が集約の loan.Status を見分けている
		return errors.New("借りている")
	}
	status, err := r.FindStatus(ctx, id)
	if err != nil {
		return err
	}
	if status == domain.StatusReturned { // 指摘: usecase が集約の loan.Status を見分けている
		return errors.New("返却済み")
	}
	return nil
}

func judgeByAny(l domain.Loan) error {
	switch any(l).(type) { // 指摘: usecase が集約の loan.Loan を見分けている
	case domain.OnLoan:
		return nil
	default:
		return errors.New("返却済み")
	}
}

func judgeBySwitch(l domain.Loan) error {
	switch l.Status() { // 指摘: usecase が集約の loan.Status を見分けている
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

func discardEvent(i domain.Item) error {
	_, err := i.GiveBack() // 指摘: GiveBack の結果を捨てている
	return err
}

func judgeByRequest(h domain.Request) error {
	switch h.(type) { // 指摘: usecase が集約の loan.Request を見分けている
	case domain.Requested:
		return nil
	case domain.Withdrawn:
		return errors.New("取消済み")
	default:
		return errors.New("知らない申込み")
	}
}
