package command

import (
	"example.com/library/api/internal/lending/loan/domain"
	loanvo "example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/tx"
)

func NewBorrowBook(m *tx.Manager, loans domain.LoanRepository, ids idgen.Generator, calendar loanvo.LibraryCalendar) *BorrowBook {
	return &BorrowBook{tx: m, loans: loans, ids: ids, calendar: calendar}
}
