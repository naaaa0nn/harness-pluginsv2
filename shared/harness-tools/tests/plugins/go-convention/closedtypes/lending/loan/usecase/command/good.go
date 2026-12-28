package command

import (
	"errors"

	"example.com/library/lending/loan/domain"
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
