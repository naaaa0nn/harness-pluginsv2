package vo

import "example.com/library/internal/crosscutting/errors"

// ErrMembershipUndefined は、上限の決まっていない会員の種類を拒む。
var ErrMembershipUndefined = errors.Define(errors.ErrInternal, "membership_undefined", "会員の種類に上限が無い")

// Membership は、貸出の上限を分ける会員の種類である。
type Membership struct{ value string }

// 会員の種類。
var (
	MembershipGeneral = Membership{value: "general"}
	MembershipStudent = Membership{value: "student"}
)

// Value は、会員の種類の識別子を返す。
func (m Membership) Value() string { return m.value }

// LoanLimit は、同時に借りられる冊数を返す。
func (m Membership) LoanLimit() (int, error) {
	switch m {
	case MembershipGeneral:
		return 5, nil
	case MembershipStudent:
		return 10, nil
	default:
		return 0, ErrMembershipUndefined
	}
}
