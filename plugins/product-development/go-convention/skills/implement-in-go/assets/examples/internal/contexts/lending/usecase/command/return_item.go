// Package command は、一つの集約だけを変える usecase である。
package command

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/tx"
	sharedvo "example.com/library/internal/shared/vo"
)

// returnTxOptions は、READ COMMITTED にする。二重の返却は、一つの貸出に返却は一件という制約が断る。
var returnTxOptions = tx.Options{Isolation: tx.ReadCommitted}

// ReturnItemUsecase は、蔵書を返す。
type ReturnItemUsecase struct {
	tx    *tx.Manager
	items item.Repository
	clock clock.Clock
}

func NewReturnItemUsecase(m *tx.Manager, items item.Repository, c clock.Clock) *ReturnItemUsecase {
	return &ReturnItemUsecase{tx: m, items: items, clock: c}
}

func (u *ReturnItemUsecase) Execute(ctx context.Context, id sharedvo.ItemID) error {
	returnedAt := vo.NewReturnedAt(u.clock.Now()) // トランザクションの外で一度だけ読む。待っても、返した日が変わらない
	_, err := u.tx.Run(ctx, returnTxOptions, func(ctx context.Context) (struct{}, error) {
		item, err := u.items.FindByID(ctx, id)
		if err != nil {
			return struct{}{}, err
		}
		returned, err := item.Return(returnedAt)
		if err != nil {
			return struct{}{}, err
		}
		return struct{}{}, u.items.ApplyReturned(ctx, returned)
	})
	// 返すのは借りた本人と限らないので、本人の一覧では確かめられない。
	// 蔵書が手元にある間は、次の人が借りられない。手放した後に送り直すと、次の人の貸出を終わらせうるので、貸出機は自動で送り直さない。
	return errors.ConfirmBy(err, "return_unconfirmed", "蔵書を手元に置いたまま、もう一度返してください。貸出中でないと表示されたら、返却は済んでいます")
}
