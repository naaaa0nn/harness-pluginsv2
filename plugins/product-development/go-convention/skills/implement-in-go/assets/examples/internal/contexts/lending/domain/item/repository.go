// Package item は、蔵書の集約と、そのリポジトリの interface である。
package item

import (
	"context"

	itemvo "example.com/library/internal/contexts/lending/domain/item/vo"
)

// Repository は、蔵書を読み、蔵書に起きたことを保存する。
type Repository interface {
	// FindByID は、蔵書を、いまの状態の型で返す。無ければ errors.ErrNotFound を返す。
	FindByID(ctx context.Context, id itemvo.ItemID) (Item, error)
	ApplyLent(ctx context.Context, evt Lent) error
	ApplyReturned(ctx context.Context, evt Returned) error
}
