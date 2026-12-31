// Package query は、読むだけの usecase と、クエリサービスの interface である。
package query

import (
	"context"

	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/domain/vo"
)

// ItemQueryService は、利用者に見せる蔵書を読む。
type ItemQueryService interface {
	// ListBorrowedItems は、利用者が借りている蔵書を、返却期限の近い順に返す。同じ期限なら蔵書の ID の順にする。無ければ空を返す。
	ListBorrowedItems(ctx context.Context, member vo.MemberID) ([]BorrowedItem, error)
}

// BorrowedItem は、借りている蔵書の一覧の一行である。
type BorrowedItem struct {
	Item itemvo.ItemID
	Due  itemvo.Due
}
