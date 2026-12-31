// api は、貸出の RPC を提供する。
package main

import (
	"context"
	"log/slog"
	"os"
	"os/signal"
	"syscall"

	"example.com/library/api/internal/app"
	"example.com/library/api/internal/authn"
	"example.com/library/api/internal/handler/lending"
	"example.com/library/api/internal/process"
	lendingv1 "example.com/library/gen/lending/v1"
	"example.com/library/internal/crosscutting/clock"
	"example.com/library/internal/crosscutting/idgen"
	"example.com/library/internal/crosscutting/log"
	"example.com/library/internal/crosscutting/rdb"
)

func main() {
	logger := log.New(os.Stdout, slog.LevelInfo)
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	err := run(ctx, logger)
	stop()
	os.Exit(process.Exit(ctx, logger, err)) // 一度だけ記録し、終了コードを返す
}

// run は、設定か方針が欠けていれば起動しない。DB が一時的に止まっていても起動し、その要求だけを断る。
func run(ctx context.Context, logger *slog.Logger) error {
	config, err := app.LoadConfig(os.Getenv)
	if err != nil {
		return err
	}
	if err := lending.CheckPolicies(lendingv1.File_lending_v1_lending_proto.Services().ByName("LendingService")); err != nil {
		return err
	}
	pool, err := rdb.NewPool(ctx, config.DatabaseURL)
	if err != nil {
		return err
	}
	defer pool.Close() // Serve が、処理中の要求を待ち終えてから閉じる
	readPool, err := rdb.NewPool(ctx, config.ReadDatabaseURL)
	if err != nil {
		return err
	}
	defer readPool.Close()
	mux := app.NewMux(app.Deps{
		Pool:          pool,
		ReadPool:      readPool,
		Logger:        logger,
		Clock:         clock.NewSystem(),
		IDs:           idgen.NewV7(),
		TokenVerifier: authn.NewRejectAll(),
	})
	return process.Serve(ctx, app.NewServer(config.Addr, mux))
}
