// Package command は、二つ以上の集約を使う usecase である。
package command

import (
	"context"

	itemdomain "example.com/library/api/internal/lending/item/domain"
	itemvo "example.com/library/api/internal/lending/item/domain/vo"
	memberdomain "example.com/library/api/internal/lending/member/domain"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/tx"
	"example.com/library/internal/shared/vo"
)

// borrowTxOptions は、「一人10冊まで」を守る。members.FindByID が利用者の行をロックしてから数えるので、
// 同じ利用者が借りる操作は一つずつ進む。待った後に最新の冊数を読むため、READ COMMITTED にする。
var borrowTxOptions = tx.Options{Isolation: tx.ReadCommitted}

// BorrowItemUsecase は、利用者が蔵書を借りる。
type BorrowItemUsecase struct {
	tx      *tx.Manager
	members memberdomain.MemberRepository
	items   itemdomain.ItemRepository
	ids     idgen.Generator
}

func NewBorrowItemUsecase(m *tx.Manager, members memberdomain.MemberRepository, items itemdomain.ItemRepository, ids idgen.Generator) *BorrowItemUsecase {
	return &BorrowItemUsecase{tx: m, members: members, items: items, ids: ids}
}

type BorrowItemInput struct {
	Member vo.MemberID
	Item   itemvo.ItemID
	LentAt itemvo.LentAt
}

func (u *BorrowItemUsecase) Execute(ctx context.Context, input BorrowItemInput) error {
	loanID := itemvo.NewLoanIDFromUUID(u.ids.NewID()) // トランザクションの外で ID を発行する
	_, err := u.tx.Run(ctx, borrowTxOptions, func(ctx context.Context) (struct{}, error) {
		member, err := u.members.FindByID(ctx, input.Member) // 先にロックする
		if err != nil {
			return struct{}{}, err
		}
		borrowed, err := member.Borrow()
		if err != nil {
			return struct{}{}, err
		}
		item, err := u.items.FindByID(ctx, input.Item)
		if err != nil {
			return struct{}{}, err
		}
		lent, err := item.Lend(loanID, borrowed.Permit, input.LentAt)
		if err != nil {
			return struct{}{}, err
		}
		return struct{}{}, u.items.ApplyLent(ctx, lent.Event)
	})
	// 一覧に出ていなくても、先の貸出が後から成立することがある。もう一度借りても、一冊に貸出中は一件という制約が、二件目を断る。
	return errors.ConfirmBy(err, "borrow_unconfirmed", "少し待ってから、借りている蔵書の一覧を見てください。出ていなければ、もう一度借りてください。貸出中と表示されたら、一覧をもう一度見てください")
}
