// Package dto は、貸出の RPC の要求と応答を変換する。
package dto

import (
	"time"

	lendingv1 "example.com/library/gen/lending/v1"
	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	"example.com/library/internal/contexts/lending/usecase/query"
	"example.com/library/internal/crosscutting/errors"
	sharedvo "example.com/library/internal/shared/vo"
)

func BorrowItemRequestToInput(msg *lendingv1.BorrowItemRequest, member sharedvo.MemberID, lentAt itemvo.LentAt) (orchestration.BorrowItemInput, error) {
	item, err := sharedvo.ParseItemID(msg.GetItemId()) // 拒む時は、理由コードを持つ具体エラーを返す
	if err != nil {
		return orchestration.BorrowItemInput{}, errors.InField(err, "item_id")
	}
	return orchestration.BorrowItemInput{Member: member, Item: item, LentAt: lentAt}, nil
}

func ReturnItemRequestToItemID(msg *lendingv1.ReturnItemRequest) (sharedvo.ItemID, error) {
	item, err := sharedvo.ParseItemID(msg.GetItemId())
	return item, errors.InField(err, "item_id")
}

func BorrowedItemsToResponse(items []query.BorrowedItem) *lendingv1.ListMyItemsResponse {
	res := &lendingv1.ListMyItemsResponse{}
	for _, item := range items {
		res.Items = append(res.Items, &lendingv1.BorrowedItem{ItemId: item.Item.Value().String(), DueOn: item.Due.Value().Format(time.DateOnly)})
	}
	return res
}
