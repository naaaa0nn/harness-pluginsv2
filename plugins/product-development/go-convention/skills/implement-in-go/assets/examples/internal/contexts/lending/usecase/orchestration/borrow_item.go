// Package orchestration は、二つ以上の集約を使う usecase である。
package orchestration

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/borrower"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// borrowTxOptions は、「一人10冊まで」を守る。borrowers.FindByID が利用者の行をロックしてから履歴を読むので、
// 同じ利用者が借りる操作は一つずつ進む。待った後に最新の履歴を読むため、READ COMMITTED にする。
var borrowTxOptions = tx.Options{Isolation: tx.ReadCommitted}

// BorrowItemUsecase は、利用者が蔵書を借りる。
type BorrowItemUsecase struct {
	tx        *tx.Manager
	borrowers borrower.Repository
	items     item.Repository
	clock     clock.Clock
}

func NewBorrowItemUsecase(m *tx.Manager, borrowers borrower.Repository, items item.Repository, c clock.Clock) *BorrowItemUsecase {
	return &BorrowItemUsecase{tx: m, borrowers: borrowers, items: items, clock: c}
}

type BorrowItemInput struct {
	Member sharedvo.MemberID
	Item   sharedvo.ItemID
}

func (u *BorrowItemUsecase) Execute(ctx context.Context, input BorrowItemInput) error {
	// 時刻は、トランザクションの外で一度だけ読む。待ったり再試行したりしても、返却期限が変わらない。
	lentAt := vo.NewLentAt(u.clock.Now())
	_, err := u.tx.Run(ctx, borrowTxOptions, func(ctx context.Context) (struct{}, error) {
		borrower, err := u.borrowers.FindByID(ctx, input.Member) // 先にロックする
		if err != nil {
			return struct{}{}, err
		}
		borrowed, err := borrower.Borrow(input.Item, lentAt)
		if err != nil {
			return struct{}{}, err
		}
		item, err := u.items.FindByID(ctx, input.Item)
		if err != nil {
			return struct{}{}, err
		}
		lent, err := item.Lend(borrowed)
		if err != nil {
			return struct{}{}, err
		}
		return struct{}{}, u.items.ApplyLent(ctx, lent)
	})
	// 一覧に出ていなくても、先の貸出が後から成立することがある。先の貸出が成立していれば、もう一度借りても断る。10冊目だったなら、貸出中でなく上限で断るので、理由によらず一覧を見てもらう。
	return errors.ConfirmBy(err, "borrow_unconfirmed", "少し待ってから、借りている蔵書の一覧を見てください。出ていなければ、もう一度借りてください。断られたら、どの理由でも、一覧をもう一度見てください")
}
