// Package app は、本番とテストが使う組み立てである。
package app

import (
	"log/slog"
	"net/http"
	"time"

	"connectrpc.com/connect"
	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/api/internal/authn"
	loanvo "example.com/library/api/internal/lending/loan/domain/vo"
	"example.com/library/api/internal/lending/loan/handler"
	"example.com/library/api/internal/lending/loan/repository"
	"example.com/library/api/internal/lending/loan/usecase/command"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/tx"
)

const (
	maxMessageBytes    = 1 << 20
	maxBodyBytes       = 1 << 21
	maxHeaderBytes     = 1 << 14
	headerTimeout      = 5 * time.Second
	requestReadTimeout = 10 * time.Second
)

type Deps struct {
	Pool, ReadPool *pgxpool.Pool
	Logger         *slog.Logger
	Clock          clock.Clock
	IDs            idgen.Generator
	TokenVerifier  authn.TokenVerifier
}

func NewMux(d Deps) http.Handler {
	loans := repository.NewLoanRepository(d.Clock)
	borrow := command.NewBorrowBook(tx.NewPostgresManager(d.Pool, d.Logger), loans, d.IDs, loanvo.NewLibraryCalendar(14))
	return NewServer(handler.NewLoanServer(borrow, d.Clock), []connect.Interceptor{handler.Authenticate(d.TokenVerifier.Verify)}).Handler
}
