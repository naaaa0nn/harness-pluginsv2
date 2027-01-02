package rdb

import (
	"regexp"

	"github.com/jackc/pgx/v5/pgconn"

	"example.com/library/internal/crosscutting/errors"
)

// Constraints は、制約（一意、外部キー、CHECK）の名前から具体エラーへの対応である。例: "loan_item_id_on_loan_key" → item.ErrItemOnLoan。
type Constraints map[string]*errors.Error

var sqlStatePattern = regexp.MustCompile(`^[0-9A-Z]{5}$`)

func SQLState(err error) string {
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok && pgErr != nil && sqlStatePattern.MatchString(pgErr.Code) {
		return pgErr.SQLState()
	}
	return ""
}
