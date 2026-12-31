// Package command は、一つの集約だけを変える usecase である。
package command

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/item"
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/tx"
)

// returnTxOptions は、READ COMMITTED にする。二重の返却は、読んだ貸出の ID を条件に消すことで防ぐ。
var returnTxOptions = tx.Options{Isolation: tx.ReadCommitted}

// ReturnItemUsecase は、蔵書を返す。
type ReturnItemUsecase struct {
	tx    *tx.Manager
	items item.Repository
}

func NewReturnItemUsecase(m *tx.Manager, items item.Repository) *ReturnItemUsecase {
	return &ReturnItemUsecase{tx: m, items: items}
}

func (u *ReturnItemUsecase) Execute(ctx context.Context, id itemvo.ItemID) error {
	_, err := u.tx.Run(ctx, returnTxOptions, func(ctx context.Context) (struct{}, error) {
		item, err := u.items.FindByID(ctx, id)
		if err != nil {
			return struct{}{}, err
		}
		res, err := item.Return()
		if err != nil {
			return struct{}{}, err
		}
		return struct{}{}, u.items.ApplyReturned(ctx, res.Event)
	})
	// 返すのは借りた本人と限らないので、本人の一覧では確かめられない。
	// 蔵書が手元にある間は、次の人が借りられない。手放した後に再送すると、次の人の貸出を終わらせうるので、画面も自動で再送しない。
	return errors.ConfirmBy(err, "return_unconfirmed", "蔵書を手元に置いたまま、もう一度返してください。貸出中でないと表示されたら、返却は済んでいます")
}
