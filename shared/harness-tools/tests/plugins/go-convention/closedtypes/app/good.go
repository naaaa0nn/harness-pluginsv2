package app

import (
	"errors"

	"example.com/library/loan"
)

func failure(s string) (loan.BorrowerID, error) {
	id, err := loan.NewBorrowerID(s)
	if err != nil {
		return loan.BorrowerID{}, err
	}
	return id, nil
}

func failureSetLater(steps []func() error) (loan.BorrowerID, error) {
	var err error
	for _, step := range steps {
		if err = step(); err != nil {
			return loan.BorrowerID{}, err
		}
	}
	return loan.NewBorrowerID("borrower-a")
}

func unchanged(changed bool, r loan.Receipt) (loan.Receipt, bool) {
	if !changed {
		return loan.Receipt{}, false
	}
	return r, true
}

func lookup(m map[string]loan.Loan) (loan.Loan, bool) {
	l, ok := m["x"]
	if !ok || l == nil {
		return nil, false
	}
	m["y"] = l
	return l, true
}

func everyCase(s loan.Status) (int, error) {
	switch s {
	case loan.StatusOnLoan:
		return 1, nil
	case loan.StatusReturned, loan.StatusLost:
		return 2, nil
	default:
		return 0, errors.New("知らない状態")
	}
}

func everyKind(l loan.Loan) (int, error) {
	switch l.(type) {
	case loan.OnLoan:
		return 1, nil
	case loan.Returned, loan.Lost:
		return 2, nil
	default:
		return 0, errors.New("知らない貸出")
	}
}

func receipt(id loan.BorrowerID) loan.Receipt {
	return loan.Receipt{Borrower: id, Status: loan.StatusOnLoan}
}
