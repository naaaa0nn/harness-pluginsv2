package vo

// BorrowPermit は、利用者がもう一冊借りてよいという許可である。
// 出すのは利用者の集約、受け取るのは蔵書の集約である。二つの集約が互いを import せずに済むよう、ここに置く。
// ほかの本番のコードが NewBorrowPermit を呼ぶことは、型では止まらない。レビューで見る。
type BorrowPermit struct{ member MemberID }

func NewBorrowPermit(member MemberID) BorrowPermit { return BorrowPermit{member} }
func (p BorrowPermit) Member() MemberID            { return p.member }
func (p BorrowPermit) IsZero() bool                { return p.member == MemberID{} }
