// Package repository は、貸出を読み書きする。
package repository

import (
	"context"
	"log/slog"

	"github.com/jackc/pgx/v5"

	"example.com/library/internal/crosscutting/errors"
)

// Repository は、貸出を読み書きする。
type Repository struct {
	conn   *pgx.Conn
	logger *slog.Logger
}

// Swallowed は、失敗を成功として返す。
func (r Repository) Swallowed(ctx context.Context) error {
	if err := r.conn.Ping(ctx); err != nil {
		return nil // lint: error is not nil
	}
	return nil
}

// Missing は、無いことを失敗と見分ける。
func (r Repository) Missing(ctx context.Context) (bool, error) {
	err := r.conn.Ping(ctx)
	if errors.Is(err, errors.ErrMissing) {
		return false, nil
	}
	return err == nil, err
}

// Truncated は、途中で切れた一覧を全件として返す。
func (r Repository) Truncated(ctx context.Context) ([]string, error) {
	rows, err := r.conn.Query(ctx, "SELECT id FROM loans") // lint: rows.Err must be checked
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var ids []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, err
		}
		ids = append(ids, id)
	}
	return ids, nil
}

// All は、切れたことを失敗として返す。
func (r Repository) All(ctx context.Context) ([]string, error) {
	rows, err := r.conn.Query(ctx, "SELECT id FROM loans")
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, pgx.RowTo[string])
}

// Record は、記録の形を確かめる。
func (r Repository) Record(ctx context.Context, id string) {
	slog.InfoContext(ctx, "読んだ")                                // lint: default logger should not be used
	r.logger.InfoContext(ctx, "読んだ "+id)                        // lint: message should be a string literal
	r.logger.InfoContext(ctx, "読んだ", slog.String("loanID", id)) // lint: keys should be written in snake_case
	r.logger.InfoContext(ctx, "読んだ", slog.String("loan_id", id))
}
