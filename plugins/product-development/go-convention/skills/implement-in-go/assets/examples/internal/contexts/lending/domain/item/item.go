package item

import (
	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
)

// Item は、蔵書である。空きか貸出中のどちらかである。
// コマンドは、起きたことだけを返す。一つの操作で一度しか判断しないので、次の状態は返さない。
//
//sumtype:decl
type Item interface {
	Lend(borrowed event.ItemBorrowedEvent) (event.ItemLentEvent, error)
	Return(loan vo.LoanID, at vo.ReturnedAt) (event.ItemReturnedEvent, error)
	sealed()
}
