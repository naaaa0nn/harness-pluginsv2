package app

import (
	"errors"
	"slices"

	"example.com/library/loan"
	"example.com/library/shelf"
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

// optional は、空のままで意味を持つ項目を書かない。
func optional(r loan.Receipt) loan.Slip { return loan.Slip{Receipt: r} }

func failureAfterSwitch(l loan.Loan) (int, error) {
	switch l.(type) {
	case loan.OnLoan:
		return 1, nil
	case loan.Returned, loan.Lost:
		return 2, nil
	}
	return 0, errors.New("知らない貸出")
}

func failureByHelper(s loan.Status) (int, error) {
	switch s {
	case loan.StatusOnLoan, loan.StatusReturned, loan.StatusLost:
		return 1, nil
	default:
		return unknown()
	}
}

func unknown() (int, error) { return 0, errors.New("知らない状態") }

func cannotFail(l loan.Loan) string {
	switch l.(type) {
	case loan.OnLoan:
		return "貸出中"
	case loan.Returned, loan.Lost:
		return "終わり"
	default:
		return "不明"
	}
}

func oneQuestion(s, other loan.Status) bool {
	if s == loan.StatusLost {
		return true
	} else if other == loan.StatusLost {
		return true
	}
	return false
}

func capacity(ids []loan.BorrowerID) []loan.BorrowerID {
	out := make([]loan.BorrowerID, 0, len(ids))
	return append(out, ids...)
}

func replaceElement(ids []loan.BorrowerID, id loan.BorrowerID) {
	ids[0] = id
}

// indexed は、作った長さのとおりに埋める。埋め忘れとの違いは、型の形では分からない。
func indexed(ids []loan.BorrowerID) []loan.BorrowerID {
	out := make([]loan.BorrowerID, len(ids))
	for i, id := range ids {
		out[i] = id
	}
	return out
}

func resultFromClosure(run func(func()), id loan.BorrowerID) loan.OnLoan {
	var got loan.OnLoan
	run(func() { got = loan.OnLoan{Borrower: id} })
	return got
}

func explicitFallback(s loan.Status) (string, error) {
	label := ""
	switch s {
	case loan.StatusOnLoan:
		label = "貸出中"
	case loan.StatusReturned, loan.StatusLost:
		label = "終わり"
	default:
		label = "確かめられない"
	}
	return label, nil
}

func mixedConditions(s loan.Status, late bool) string {
	switch {
	case late:
		return "延滞"
	case s == loan.StatusOnLoan:
		return "貸出中"
	case s == loan.StatusLost:
		return "紛失"
	default:
		return ""
	}
}

// oneof は、未設定の nil を、場合の一つとして扱う。
func oneof(r *shelf.Request) (string, error) {
	switch place := r.GetPlace().(type) {
	case *shelf.Request_Room:
		return place.Room, nil
	default:
		return "", nil
	}
}

func oneCondition(s loan.Status) string {
	if s == loan.StatusLost {
		return "紛失"
	}
	return ""
}

// backToInterface は、型引数の値を、封じた interface に戻してから分ける。漏れは gochecksumtype が見つける。
func backToInterface[L loan.Loan](l L) string {
	switch loan.Loan(l).(type) {
	case loan.OnLoan:
		return "貸出中"
	case loan.Returned, loan.Lost:
		return "終わり"
	default:
		return ""
	}
}

func count(n *int) { *n = 1 }

// found は、見つけた一つを、具象型のポインタで持つ。封じた interface には渡さない。
type found struct{ last *loan.Returned }

func lastReturned(ls []loan.Loan) (found, error) {
	var f found
	for _, l := range ls {
		switch l := l.(type) {
		case loan.OnLoan, loan.Lost:
		case loan.Returned:
			f.last = &l
		default:
			return found{}, errors.New("知らない貸出")
		}
	}
	return f, nil
}

func complete(ids []loan.BorrowerID) error {
	if slices.Contains(ids, loan.BorrowerID{}) {
		return errors.New("空の番号が混ざっている")
	}
	return nil
}
