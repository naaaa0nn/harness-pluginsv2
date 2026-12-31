// Package lending は、貸出の RPC の入口である。
package lending

import (
	"context"
	"log/slog"

	"connectrpc.com/connect"

	"example.com/library/api/internal/handler/lending/dto"
	lendingv1 "example.com/library/gen/lending/v1"
	"example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	readusecase "example.com/library/internal/contexts/lending/usecase/query"
	"example.com/library/internal/crosscutting/log"
	sharedvo "example.com/library/internal/shared/vo"
)

// LendingServer は、貸出の RPC の入口である。
type LendingServer struct {
	borrowItem     *orchestration.BorrowItemUsecase
	getCurrentLoan *readusecase.GetCurrentLoanUsecase
	returnItem     *command.ReturnItemUsecase
	listMyItems    *readusecase.ListMyItemsUsecase
}

func NewLendingServer(borrowItem *orchestration.BorrowItemUsecase, getCurrentLoan *readusecase.GetCurrentLoanUsecase, returnItem *command.ReturnItemUsecase, listMyItems *readusecase.ListMyItemsUsecase) *LendingServer {
	return &LendingServer{borrowItem: borrowItem, getCurrentLoan: getCurrentLoan, returnItem: returnItem, listMyItems: listMyItems}
}

func (s *LendingServer) BorrowItem(ctx context.Context, req *connect.Request[lendingv1.BorrowItemRequest]) (*connect.Response[lendingv1.BorrowItemResponse], error) {
	actor, err := RequireActor(ctx) // 認可の interceptor が解決した主体
	if err != nil {
		return nil, err
	}
	input, err := dto.BorrowItemRequestToInput(req.Msg, actor.MemberID())
	if err != nil {
		return nil, err
	}
	recordTarget(ctx, input.Item)
	if err := s.borrowItem.Execute(ctx, input); err != nil {
		return nil, err
	}
	return connect.NewResponse(&lendingv1.BorrowItemResponse{}), nil
}

func (s *LendingServer) GetCurrentLoan(ctx context.Context, req *connect.Request[lendingv1.GetCurrentLoanRequest]) (*connect.Response[lendingv1.GetCurrentLoanResponse], error) {
	item, err := dto.GetCurrentLoanRequestToItemID(req.Msg)
	if err != nil {
		return nil, err
	}
	recordTarget(ctx, item)
	loan, err := s.getCurrentLoan.Execute(ctx, item) // だれが返してもよいので、だれでも読める
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(dto.CurrentLoanToResponse(loan)), nil
}

func (s *LendingServer) ReturnItem(ctx context.Context, req *connect.Request[lendingv1.ReturnItemRequest]) (*connect.Response[lendingv1.ReturnItemResponse], error) {
	input, err := dto.ReturnItemRequestToInput(req.Msg)
	if err != nil {
		return nil, err
	}
	recordTarget(ctx, input.Item)
	if err := s.returnItem.Execute(ctx, input); err != nil { // だれが返してもよいので、主体を渡さない
		return nil, err
	}
	return connect.NewResponse(&lendingv1.ReturnItemResponse{}), nil
}

func (s *LendingServer) ListMyItems(ctx context.Context, _ *connect.Request[lendingv1.ListMyItemsRequest]) (*connect.Response[lendingv1.ListMyItemsResponse], error) {
	actor, err := RequireActor(ctx)
	if err != nil {
		return nil, err
	}
	items, err := s.listMyItems.Execute(ctx, actor.MemberID()) // 見る相手は主体に限る。要求では受け取らない
	if err != nil {
		return nil, err
	}
	return connect.NewResponse(dto.BorrowedItemsToResponse(items)), nil
}

func recordTarget(ctx context.Context, item sharedvo.ItemID) {
	if op := log.OperationFromContext(ctx); op != nil {
		op.Target = slog.String("item_id", item.Value().String())
	}
}
