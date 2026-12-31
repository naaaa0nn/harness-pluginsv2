// Package marshaller は、DB の行とドメインのイベントを変換する。
package marshaller

import (
	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/repository/sqlcgen"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	sharedvo "example.com/library/internal/shared/vo"
)

// RowsToHistory は、貸出ごとの行を、貸したことと返したことに分ける。期限と罰則は保存した値を使い、計算し直さない。
// 借り手の履歴の行も、同じ形なので型変換して渡す。
func RowsToHistory(rows []sqlcgen.ListItemHistoryRow) (event.History, error) {
	lents := make([]event.Lent, 0, len(rows))
	var returns []event.Returned
	for _, row := range rows {
		number, err := vo.NewLoanNumber(int(row.LoanNo))
		if err != nil {
			return event.History{}, errors.With(errors.Stored(err, "restore_loan_number"), "item_id", row.ItemID.String())
		}
		item := sharedvo.NewItemIDFromUUID(row.ItemID.Bytes)
		lents = append(lents, event.NewLent(item, number, sharedvo.NewMemberIDFromUUID(row.MemberID.Bytes), vo.NewLentAt(row.LentAt), vo.NewDue(row.DueOn)))
		if !row.ReturnedAt.Valid {
			continue
		}
		at := vo.NewReturnedAt(row.ReturnedAt.Time)
		if row.LastDay.Valid {
			returns = append(returns, event.NewLateReturned(item, number, at, vo.NewPenalty(row.LastDay.Time)))
			continue
		}
		returns = append(returns, event.NewReturned(item, number, at))
	}
	return event.NewHistory(lents, returns), nil
}

func LentToInsertLoanParams(evt event.Lent) sqlcgen.InsertLoanParams {
	return sqlcgen.InsertLoanParams{
		ItemID:   rdb.UUIDColumn(evt.Item().Value()),
		LoanNo:   int32(evt.Number().Value()),
		MemberID: rdb.UUIDColumn(evt.Member().Value()),
		LentAt:   evt.LentAt().Value(),
		DueOn:    evt.Due().Value(),
	}
}

func ReturnedToInsertLoanReturnParams(evt event.Returned) sqlcgen.InsertLoanReturnParams {
	return sqlcgen.InsertLoanReturnParams{ItemID: rdb.UUIDColumn(evt.Item().Value()), LoanNo: int32(evt.Number().Value()), ReturnedAt: evt.ReturnedAt().Value()}
}

func PenaltyToInsertLoanPenaltyParams(evt event.Returned, penalty vo.Penalty) sqlcgen.InsertLoanPenaltyParams {
	return sqlcgen.InsertLoanPenaltyParams{ItemID: rdb.UUIDColumn(evt.Item().Value()), LoanNo: int32(evt.Number().Value()), LastDay: penalty.Value()}
}
