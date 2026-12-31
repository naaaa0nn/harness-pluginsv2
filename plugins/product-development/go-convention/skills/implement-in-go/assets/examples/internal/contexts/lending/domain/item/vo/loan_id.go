package vo

import "uuid"

// LoanID は、一回の貸出の ID である。同じ蔵書でも、貸すたびに変わる。
type LoanID struct{ v uuid.UUID }

func NewLoanIDFromUUID(u uuid.UUID) LoanID { return LoanID{u} }
func (i LoanID) Value() uuid.UUID          { return i.v }
func (i LoanID) String() string            { return i.v.String() }
func (i LoanID) IsZero() bool              { return i.v == uuid.UUID{} }
