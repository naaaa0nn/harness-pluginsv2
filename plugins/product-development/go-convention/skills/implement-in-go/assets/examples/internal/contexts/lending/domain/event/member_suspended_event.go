package event

import (
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// MemberSuspendedEvent は、利用者を貸出停止にしたことである。止まるのは、返しに来た人でなく、借りた人である。
type MemberSuspendedEvent struct {
	member sharedvo.MemberID
	at     vo.ReturnedAt // 遅れて返した時刻に、停止が始まる
	until  vo.SuspendedUntil
}

func NewMemberSuspendedEvent(member sharedvo.MemberID, at vo.ReturnedAt, until vo.SuspendedUntil) MemberSuspendedEvent {
	return MemberSuspendedEvent{member: member, at: at, until: until}
}

func (e MemberSuspendedEvent) Member() sharedvo.MemberID         { return e.member }
func (e MemberSuspendedEvent) SuspendedAt() vo.ReturnedAt        { return e.at }
func (e MemberSuspendedEvent) SuspendedUntil() vo.SuspendedUntil { return e.until }
