// Package handler は、貸出の RPC の入口である。
package handler

import (
	"context"
	"log/slog"

	"connectrpc.com/connect"

	"example.com/library/api/internal/authorization"
	itemvo "example.com/library/api/internal/lending/item/domain/vo"
	"example.com/library/api/internal/lending/item/handler/dto"
	"example.com/library/api/internal/lending/item/usecase/command"
	readusecase "example.com/library/api/internal/lending/item/usecase/query"
	orchestration "example.com/library/api/internal/lending/orchestration/usecase/command"
	lendingv1 "example.com/library/gen/lending/v1"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/log"
)

// LendingServer は、貸出の RPC の入口である。
type LendingServer struct {
	borrowItem  *orchestration.BorrowItemUsecase
	returnItem  *command.ReturnItemUsecase
	listMyItems *readusecase.ListMyItemsUsecase
	clock       clock.Clock
}

func NewLendingServer(borrowItem *orchestration.BorrowItemUsecase, returnItem *command.ReturnItemUsecase, listMyItems *readusecase.ListMyItemsUsecase, c clock.Clock) *LendingServer {
	return &LendingServer{borrowItem: borrowItem, returnItem: returnItem, listMyItems: listMyItems, clock: c}
}

func (s *LendingServer) BorrowItem(ctx context.Context, req *connect.Request[lendingv1.BorrowItemRequest]) (*connect.Response[lendingv1.BorrowItemResponse], error) {
	actor, err := authorization.RequireActor(ctx) // 認可の interceptor が解決した主体
	if err != nil {
		return nil, err
	}
	// 返却期限を決める時刻は、入口で一度だけ取る
	input, err := dto.BorrowItemRequestToInput(req.Msg, actor.MemberID(), itemvo.NewLentAt(s.clock.Now()))
	if err != nil {
		return nil, err
	}
	recordTarget(ctx, input.Item)
	if err := s.borrowItem.Execute(ctx, input); err != nil {
		return nil, err
	}
	return connect.NewResponse(&lendingv1.BorrowItemResponse{}), nil
}

func (s *LendingServer) ReturnItem(ctx context.Context, req *connect.Request[lendingv1.ReturnItemRequest]) (*connect.Response[lendingv1.ReturnItemResponse], error) {
	item, err := dto.ReturnItemRequestToItemID(req.Msg)
	if err != nil {
		return nil, err
	}
	recordTarget(ctx, item)
	if err := s.returnItem.Execute(ctx, item); err != nil { // だれが返してもよいので、主体を渡さない
		return nil, err
	}
	return connect.NewResponse(&lendingv1.ReturnItemResponse{}), nil
}

func (s *LendingServer) ListMyItems(ctx context.Context, _ *connect.Request[lendingv1.ListMyItemsRequest]) (*connect.Response[lendingv1.ListMyItemsResponse], error) {
	actor, err := authorization.RequireActor(ctx)
	if err != nil {
		return nil, err
	}
	items, err := s.listMyItems.Execute(ctx, actor.MemberID()) // 見る相手は主体に限る。要求では受け取らない
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(dto.BorrowedItemsToResponse(items)), nil
}

func recordTarget(ctx context.Context, item itemvo.ItemID) {
	if op := log.OperationFromContext(ctx); op != nil {
		op.Target = slog.String("item_id", item.String())
	}
}
