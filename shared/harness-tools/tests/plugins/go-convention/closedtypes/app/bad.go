// Package app は、closedtypes が指摘する書き方と、しない書き方の見本である。
package app

import "example.com/library/loan"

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

type embedded struct{ loan.Loan } // 指摘: 埋め込む

func overwrite() {
	loan.StatusLost = loan.StatusOnLoan // 指摘: 書き換えている
}

func missingKey(m map[string]loan.BorrowerID) loan.BorrowerID {
	return m["x"] // 指摘: 対応表に無いとき
}
