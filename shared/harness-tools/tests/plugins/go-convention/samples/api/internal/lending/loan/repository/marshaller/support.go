package marshaller

import (
	"example.com/library/api/internal/lending/loan/domain"
	"example.com/library/api/internal/lending/loan/repository/sqlcgen"
	"example.com/library/internal/crosscutting/rdb"
)

func LentToInsertLoanParams(evt domain.Lent) sqlcgen.InsertLoanParams {
	return sqlcgen.InsertLoanParams{
		LoanID: rdb.UUIDColumn(evt.LoanID().Value()),
		UserID: rdb.UUIDColumn(evt.User().Value()),
		BookID: rdb.UUIDColumn(evt.Book().Value()),
		LentAt: evt.LentAt().Value(),
		DueOn:  evt.Due().Value(),
	}
}

func LentToInsertActiveLoanParams(evt domain.Lent) sqlcgen.InsertActiveLoanParams {
	return sqlcgen.InsertActiveLoanParams{
		LoanID:  rdb.UUIDColumn(evt.LoanID().Value()),
		BookID:  rdb.UUIDColumn(evt.Book().Value()),
		UserID:  rdb.UUIDColumn(evt.User().Value()),
		Version: evt.Version().Value(),
	}
}
