// Package member は、利用者の集約と、そのリポジトリの interface である。
package member

import (
	membervo "example.com/library/internal/contexts/lending/domain/member/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/crosscutting/errors"
)

var ErrLoanLimit = errors.Define(errors.ErrPrecondition, "loan_limit", "借りられる冊数の上限に達した")

const loanLimit = 10

// Member は、図書館に登録した利用者である。
type Member struct {
	id   vo.MemberID
	lent membervo.LentCount
}

// Restore は、登録と、貸出中の蔵書を数えた冊数から、利用者を復元する。
func Restore(id vo.MemberID, lent membervo.LentCount) Member { return Member{id: id, lent: lent} }

type BorrowResult struct {
	Next   Member
	Permit vo.BorrowPermit
}

// Borrow は、上限に達していなければ、もう一冊借りる許可を出す。
func (m Member) Borrow() (BorrowResult, error) {
	if m.lent.Value() >= loanLimit {
		return BorrowResult{}, ErrLoanLimit
	}
	return BorrowResult{Next: Member{id: m.id, lent: m.lent.Next()}, Permit: vo.NewBorrowPermit(m.id)}, nil
}
