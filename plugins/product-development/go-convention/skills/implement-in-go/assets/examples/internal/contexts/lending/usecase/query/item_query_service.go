// Package query は、読むだけの usecase と、クエリサービスの interface である。
package query

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// ItemQueryService は、利用者と貸出機に見せる蔵書を読む。
type ItemQueryService interface {
	// ListBorrowedItems は、利用者が借りている蔵書を、返却期限の近い順に返す。同じ期限なら蔵書の ID の順にする。無ければ空を返す。
	ListBorrowedItems(ctx context.Context, member sharedvo.MemberID) ([]BorrowedItem, error)
	// FindCurrentLoan は、蔵書の今の貸出を返す。貸出中でなければ errors.ErrNotFound を返す。
	FindCurrentLoan(ctx context.Context, item sharedvo.ItemID) (CurrentLoan, error)
}

// BorrowedItem は、借りている蔵書の一覧の一行である。
type BorrowedItem struct {
	Item  sharedvo.ItemID
	Title string
	Due   vo.Due
}

// CurrentLoan は、返す時に指す貸出である。だれでも読めるので、借りている人は持たない。
type CurrentLoan struct {
	Item  sharedvo.ItemID
	Title string
	Loan  vo.LoanID
}
