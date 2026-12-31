// Package vo は、貸出のコンテキストの中で、二つ以上の集約が使う値オブジェクトである。ほかのコンテキストからは使わない。
package vo

import sharedvo "example.com/library/internal/shared/vo"

// BorrowPermit は、利用者がもう一冊借りてよいという許可である。
// 出すのは利用者の集約、受け取るのは蔵書の集約である。二つの集約が互いを import せずに済むよう、ここに置く。
// ほかの本番のコードが NewBorrowPermit を呼ぶことは、型では止まらない。レビューで見る。
type BorrowPermit struct{ member sharedvo.MemberID }

func NewBorrowPermit(member sharedvo.MemberID) BorrowPermit { return BorrowPermit{member} }
func (p BorrowPermit) Member() sharedvo.MemberID            { return p.member }
