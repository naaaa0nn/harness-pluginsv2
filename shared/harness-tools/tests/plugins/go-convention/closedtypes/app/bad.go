// Package app は、closedtypes が指摘する書き方と、しない書き方の見本である。
package app

import (
	"example.com/library/loan"
	"example.com/library/result"
)

func missingCase(s loan.Status) string {
	switch s { // 指摘: StatusLost
	case loan.StatusOnLoan, loan.StatusReturned:
		return "ある"
	default:
		return "?"
	}
}

var labels = map[loan.Status]string{loan.StatusOnLoan: "貸出中"} // 指摘: StatusLost, StatusReturned

func zeroVar() loan.BorrowerID {
	var id loan.BorrowerID // 指摘: 検証を通っていない
	return id
}

func zeroLiteral() loan.Status { return loan.Status{} } // 指摘: 検証を通っていない

func zeroNew() *loan.BorrowerID { return new(loan.BorrowerID) } // 指摘: 検証を通っていない

func omitted() loan.Receipt {
	return loan.Receipt{Status: loan.StatusOnLoan} // 指摘: Borrower
}

func omittedSum() loan.Shelving {
	return loan.Shelving{Memo: "急ぎ"} // 指摘: Loan
}

func omittedNested() loan.Slip {
	return loan.Slip{Memo: "急ぎ"} // 指摘: Receipt
}

func successWithZero() (loan.Receipt, error) {
	return loan.Receipt{}, nil // 指摘: Borrower, Status
}

func successWithUnsetError() (loan.BorrowerID, error) {
	var err error
	return loan.BorrowerID{}, err // 指摘: 検証を通っていない
}

func assertion(l loan.Loan) bool {
	_, ok := l.(loan.OnLoan) // 指摘: 型アサーション
	return ok
}

func nilReturn() loan.Loan { return nil } // 指摘: nil

func nilArgument() { take(nil) } // 指摘: nil

func take(loan.Loan) {}

func pointer() loan.Loan { return &loan.Lost{} } // 指摘: ポインタ

func pointerElement() []loan.Loan { return []loan.Loan{&loan.Lost{}} } // 指摘: ポインタ

func pointerArgument(l loan.Lost) { take(&l) } // 指摘: ポインタ

func pointerConverted(l loan.Lost) loan.Loan { return loan.Loan(&l) } // 指摘: ポインタ

func pointerDeclared(l loan.Lost) loan.Loan {
	var kept loan.Loan = &l // 指摘: ポインタ
	return kept
}

func pointerSent(ch chan<- loan.Loan, l loan.Lost) { ch <- &l } // 指摘: ポインタ

func nilDeclared() loan.Loan {
	var none loan.Loan = nil // 指摘: nil
	return none
}

type embedded struct{ loan.Loan } // 指摘: 埋め込む

func overwrite() {
	loan.StatusLost = loan.StatusOnLoan // 指摘: 書き換えている
}

func missingKey(m map[string]loan.BorrowerID) loan.BorrowerID {
	return m["x"] // 指摘: 対応表に無いとき
}

func defaultWithoutError(l loan.Loan) (int, error) {
	switch l.(type) {
	case loan.OnLoan:
		return 1, nil
	case loan.Returned, loan.Lost:
		return 2, nil
	default: // 指摘: 成功として通している
		return 0, nil
	}
}

func noDefault(s loan.Status) (int, error) {
	n := 0
	switch s { // 指摘: default が無い
	case loan.StatusOnLoan:
		n = 1
	case loan.StatusReturned, loan.StatusLost:
		n = 2
	}
	return n, nil
}

func ifChain(s loan.Status) int {
	if s == loan.StatusOnLoan { // 指摘: if の並びで分けている
		return 1
	} else if loan.StatusReturned == s || s == loan.StatusLost {
		return 2
	}
	return 0
}

func conditionSwitch(s loan.Status) int {
	switch { // 指摘: if の並びで分けている
	case s == loan.StatusOnLoan:
		return 1
	case s == loan.StatusLost:
		return 2
	}
	return 0
}

func throughAny(l loan.Loan) int {
	switch any(l).(type) { // 指摘: any に変えてから分けている
	case loan.OnLoan:
		return 1
	}
	return 0
}

func throughTypeParameter[L loan.Loan](l L) int {
	switch any(l).(type) { // 指摘: any に変えてから分けている
	case loan.OnLoan:
		return 1
	}
	return 0
}

func nilElement() []loan.Loan { return []loan.Loan{nil} } // 指摘: nil

func nilAppend(ls []loan.Loan) []loan.Loan { return append(ls, nil) } // 指摘: nil

func genericPointer() result.Result[int] { return &result.Ok[int]{Value: 1} } // 指摘: ポインタ

func genericZero() result.Box[int] { return result.Box[int]{} } // 指摘: 検証を通っていない
