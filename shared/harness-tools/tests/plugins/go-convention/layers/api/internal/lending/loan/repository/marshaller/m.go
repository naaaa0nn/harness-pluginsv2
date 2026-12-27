package marshaller

import (
	"example.com/library/api/internal/lending/loan/domain"
	"example.com/library/api/internal/lending/loan/repository/sqlcgen"
)

func ReturnedToRow(evt domain.Returned) sqlcgen.Row { return sqlcgen.Row{ID: evt.ID.Value()} }
