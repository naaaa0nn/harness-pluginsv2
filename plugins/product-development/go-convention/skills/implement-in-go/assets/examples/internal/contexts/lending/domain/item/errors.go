package item

import (
	"example.com/library/internal/crosscutting/errors"
)

var (
	ErrItemOnLoan    = errors.Define(errors.ErrPrecondition, "item_on_loan", "蔵書は貸出中")
	ErrItemNotOnLoan = errors.Define(errors.ErrPrecondition, "item_not_on_loan", "蔵書は貸出中でない")
	// ErrItemChanged は、返そうとした貸出が、もう終わっていることを表す。
	ErrItemChanged = errors.Define(errors.ErrConflict, "item_changed", "蔵書の状態が先に変わった")
	ErrOtherItem   = errors.Define(errors.ErrInternal, "other_item", "借り手が借りたのは、別の蔵書である")
)
