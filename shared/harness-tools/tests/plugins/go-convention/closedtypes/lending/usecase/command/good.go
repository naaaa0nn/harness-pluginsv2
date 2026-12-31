package command

import (
	"errors"

	"example.com/library/lending/domain/event"
	domain "example.com/library/lending/domain/loan"
	"example.com/library/lending/domain/loan/vo"
	"example.com/library/shelf"
)

type repository interface {
	Find(domain.LoanID) (domain.Loan, error)
	Apply(domain.ReturnResult) error
}

func execute(r repository, id, expected domain.LoanID) error {
	if id != expected {
		return errors.New("別の貸出")
	}
	l, err := r.Find(id)
	if err != nil {
		return err
	}
	if l == nil {
		return errors.New("貸出が無い")
	}
	res, changed := l.Extend()
	if !changed {
		return nil
	}
	if err := r.Apply(res); err != nil {
		return err
	}
	if _, onShelf := l.Shelf(); onShelf {
		return nil
	}
	res, err = l.Return()
	if err != nil {
		return err
	}
	return r.Apply(res)
}

func exists(r repository, id domain.LoanID) error {
	_, err := r.Find(id)
	return err
}

// follow は、集約が決めた「次にすること」を実行する。
func follow(s domain.Step) (string, error) {
	switch s := s.(type) {
	case domain.Notify:
		if s.Kind == domain.NoticeMail {
			return "メール", nil
		}
		return "SMS", nil
	case domain.Finish:
		return "", nil
	default:
		return "", errors.New("知らない手順")
	}
}

// afterReturn は、コマンドの結果に入った次の状態で、手順を分ける。
func afterReturn(res domain.ReturnResult) (string, error) {
	switch res.Next.(type) {
	case domain.OnLoan:
		return "", nil
	case domain.Returned:
		return "棚へ戻す", nil
	default:
		return "", errors.New("知らない貸出")
	}
}

type request struct{ Notice domain.Notice }

// byInput は、入力の種類で手順を分ける。
func byInput(r request) (string, error) {
	switch r.Notice {
	case domain.NoticeMail:
		return "メール", nil
	case domain.NoticeSMS:
		return "SMS", nil
	default:
		return "", errors.New("知らない知らせ")
	}
}

// missingInput も、漏れは止める。
func missingInput(r request) (string, error) {
	switch r.Notice { // 指摘: NoticeSMS
	case domain.NoticeMail:
		return "メール", nil
	default:
		return "", errors.New("知らない知らせ")
	}
}

// sameShelf は、集約の外の値を比べる。集約の状態を見ていない。
func sameShelf(s shelf.Kind) bool { return s == shelf.KindOpen }

func valid(s string) error {
	_, err := domain.NewLoanID(s)
	return err
}

// ignoredError の捨てた error は、errcheck が見つける。
func ignoredError(l domain.Loan) domain.ReturnResult {
	l.Return()
	res, _ := l.Return()
	return res
}

// giveBack は、起きたことを受け取って渡す。
func giveBack(i domain.Item, apply func(event.ReturnedEvent) error) error {
	evt, err := i.GiveBack()
	if err != nil {
		return err
	}
	return apply(evt)
}

// byWeek は、値オブジェクトの単位を比べる。集約の状態ではない。
func byWeek(p vo.Period) bool { return p.Longer().Unit() == vo.UnitWeek }
