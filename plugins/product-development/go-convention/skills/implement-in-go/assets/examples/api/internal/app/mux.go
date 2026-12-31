// Package app は、API の実装を組み立てる。
package app

import (
	"log/slog"
	"net/http"

	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/api/internal/authn"
	"example.com/library/api/internal/lending/item/handler"
	"example.com/library/api/internal/lending/item/query"
	itemrepository "example.com/library/api/internal/lending/item/repository"
	"example.com/library/api/internal/lending/item/usecase/command"
	readusecase "example.com/library/api/internal/lending/item/usecase/query"
	memberrepository "example.com/library/api/internal/lending/member/repository"
	orchestration "example.com/library/api/internal/lending/orchestration/usecase/command"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/tx"
)

// Deps は、環境で変わるものだけを持つ。
type Deps struct {
	Pool, ReadPool *pgxpool.Pool
	Logger         *slog.Logger
	Clock          clock.Clock
	IDs            idgen.Generator
	TokenVerifier  authn.TokenVerifier
}

// NewMux は、RPC の入口を組み立てる。本番の run とテストが、同じものを呼ぶ。
func NewMux(d Deps) http.Handler {
	manager := tx.NewPostgresManager(d.Pool, d.Logger)
	items := itemrepository.NewItemRepository(d.Clock)
	server := handler.NewLendingServer(
		orchestration.NewBorrowItemUsecase(manager, memberrepository.NewMemberRepository(), items, d.IDs),
		command.NewReturnItemUsecase(manager, items),
		readusecase.NewListMyItemsUsecase(tx.NewPostgresReadManager(d.ReadPool, d.Logger), query.NewItemQueryService()),
		d.Clock,
	)
	return newHandler(d.Logger, server,
		handler.OperationLogger(d.Logger, d.Clock.Now, func() string { return d.IDs.NewID().String() }),
		handler.Authenticate(d.TokenVerifier.Verify),
		handler.Authorize(),
	)
}
