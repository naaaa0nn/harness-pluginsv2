package item

import (
	"example.com/library/internal/crosscutting/errors"
)

var (
	ErrItemOnLoan    = errors.Define(errors.ErrPrecondition, "item_on_loan", "蔵書は貸出中")
	ErrItemNotOnLoan = errors.Define(errors.ErrPrecondition, "item_not_on_loan", "蔵書は貸出中でない")
	ErrMissingID     = errors.Define(errors.ErrInternal, "id_missing", "蔵書か貸出の ID が無い")
	ErrMissingPermit = errors.Define(errors.ErrInternal, "permit_missing", "貸出の許可が無い")
	ErrMissingLentAt = errors.Define(errors.ErrInternal, "lent_at_missing", "貸した時刻が無い")
)
