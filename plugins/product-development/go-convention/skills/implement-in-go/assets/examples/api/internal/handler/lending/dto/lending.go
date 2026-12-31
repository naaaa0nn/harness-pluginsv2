// Package dto は、貸出の RPC の要求と応答を変換する。
package dto

import (
	"time"

	lendingv1 "example.com/library/gen/lending/v1"
	"example.com/library/internal/contexts/lending/domain/vo"
	"example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	"example.com/library/internal/contexts/lending/usecase/query"
	"example.com/library/internal/crosscutting/errors"
	sharedvo "example.com/library/internal/shared/vo"
)

func BorrowItemRequestToInput(msg *lendingv1.BorrowItemRequest, member sharedvo.MemberID) (orchestration.BorrowItemInput, error) {
	item, err := sharedvo.ParseItemID(msg.GetItemId()) // 拒む時は、理由コードを持つ具体エラーを返す
	if err != nil {
		return orchestration.BorrowItemInput{}, errors.InField(err, "item_id")
	}
	return orchestration.BorrowItemInput{Member: member, Item: item}, nil
}

func GetCurrentLoanRequestToItemID(msg *lendingv1.GetCurrentLoanRequest) (sharedvo.ItemID, error) {
	item, err := sharedvo.ParseItemID(msg.GetItemId())
	return item, errors.InField(err, "item_id")
}

func CurrentLoanToResponse(loan query.CurrentLoan) *lendingv1.GetCurrentLoanResponse {
	return &lendingv1.GetCurrentLoanResponse{ItemId: loan.Item.Value().String(), Title: loan.Title, LoanId: loan.Loan.Value().String()}
}

func ReturnItemRequestToInput(msg *lendingv1.ReturnItemRequest) (command.ReturnItemInput, error) {
	item, err := sharedvo.ParseItemID(msg.GetItemId())
	if err != nil {
		return command.ReturnItemInput{}, errors.InField(err, "item_id")
	}
	loan, err := vo.ParseLoanID(msg.GetLoanId())
	if err != nil {
		return command.ReturnItemInput{}, errors.InField(err, "loan_id")
	}
	return command.ReturnItemInput{Item: item, Loan: loan}, nil
}

func BorrowedItemsToResponse(items []query.BorrowedItem) *lendingv1.ListMyItemsResponse {
	res := &lendingv1.ListMyItemsResponse{}
	for _, item := range items {
		res.Items = append(res.Items, &lendingv1.BorrowedItem{ItemId: item.Item.Value().String(), DueOn: item.Due.Value().Format(time.DateOnly), Title: item.Title})
	}
	return res
}
