package item

import (
	"example.com/library/internal/crosscutting/errors"
)

var (
	ErrItemOnLoan    = errors.Define(errors.ErrPrecondition, "item_on_loan", "蔵書は貸出中")
	ErrItemNotOnLoan = errors.Define(errors.ErrPrecondition, "item_not_on_loan", "蔵書は貸出中でない")
	// ErrItemChanged は、要求を受けてから確定するまでに、別の操作が蔵書の状態を変えたことを表す。
	ErrItemChanged     = errors.Define(errors.ErrConflict, "item_changed", "蔵書の状態が先に変わった")
	ErrMissingBorrowed = errors.Define(errors.ErrInternal, "borrowed_missing", "借り手が借りたことを受け取っていない")
	ErrOtherItem       = errors.Define(errors.ErrInternal, "other_item", "借り手が借りたのは、別の蔵書である")
	ErrMissingTime     = errors.Define(errors.ErrInternal, "time_missing", "貸した時刻か返した時刻が無い")
)
