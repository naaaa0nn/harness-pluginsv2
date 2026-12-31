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

// returnTxOptions は、READ COMMITTED にする。二重の返却は、貸出中の貸出だけを終わらせる UPDATE が断る。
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

type ReturnItemInput struct {
	Item sharedvo.ItemID
	Loan vo.LoanID // 終わらせる貸出。やり直す時も同じ値を渡す
}

func (u *ReturnItemUsecase) Execute(ctx context.Context, input ReturnItemInput) error {
	_, err := u.tx.Run(ctx, returnTxOptions, func(ctx context.Context) (struct{}, error) {
		item, err := u.items.FindByID(ctx, input.Item)
		if err != nil {
			return struct{}{}, err
		}
		returned, err := item.Return(input.Loan, vo.NewReturnedAt(u.clock.Now())) // 時計は、蔵書を読んだ後に読む
		if err != nil {
			return struct{}{}, err
		}
		return struct{}{}, u.items.ApplyReturned(ctx, returned)
	})
	// 返すのは借りた本人と限らないので、本人の一覧では確かめられない。
	// 同じ貸出を指す限り、次の人の貸出は終わらないので、いつやり直してもよい。
	return errors.ConfirmBy(err, "return_unconfirmed", "もう一度返してください。貸出中でないか、先に変わったと表示されたら、返却は済んでいます")
}
