// Package app は、API の実装を組み立てる。
package app

import (
	"log/slog"
	"net/http"

	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/api/internal/authn"
	"example.com/library/api/internal/handler/lending"
	"example.com/library/api/internal/interceptor"
	"example.com/library/internal/contexts/lending/query"
	"example.com/library/internal/contexts/lending/repository"
	"example.com/library/internal/contexts/lending/usecase/command"
	"example.com/library/internal/contexts/lending/usecase/orchestration"
	readusecase "example.com/library/internal/contexts/lending/usecase/query"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/tx"
)

// Deps は、環境で変わるものだけを持つ。
type Deps struct {
	Pool, ReadPool *pgxpool.Pool
	Logger         *slog.Logger
	Clock          clock.Clock
	IDs            idgen.Generator // 要求、貸出、貸出停止の ID
	TokenVerifier  authn.TokenVerifier
}

// NewMux は、RPC の入口を組み立てる。本番の run とテストが、同じものを呼ぶ。
func NewMux(d Deps) http.Handler {
	manager := tx.NewPostgresManager(d.Pool, d.Logger)
	items := repository.NewItemRepository(d.IDs)
	reader, views := tx.NewPostgresReadManager(d.ReadPool, d.Logger), query.NewItemQueryService()
	server := lending.NewLendingServer(
		orchestration.NewBorrowItemUsecase(manager, repository.NewBorrowerRepository(), items, d.Clock),
		readusecase.NewGetCurrentLoanUsecase(reader, views),
		command.NewReturnItemUsecase(manager, items, d.Clock),
		readusecase.NewListMyItemsUsecase(reader, views),
	)
	return newHandler(d.Logger, server,
		interceptor.OperationLogger(d.Logger, d.Clock.Now, func() string { return d.IDs.NewID().String() }),
		interceptor.Authenticate(d.TokenVerifier.Verify),
		lending.Authorize(),
	)
}
