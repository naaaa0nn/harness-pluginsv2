// Package domain は、蔵書の集約と、そのリポジトリの interface である。
package domain

import (
	"context"

	itemvo "example.com/library/api/internal/lending/item/domain/vo"
)

// ItemRepository は、蔵書を読み、蔵書に起きたことを保存する。
type ItemRepository interface {
	// FindByID は、蔵書を、いまの状態の型で返す。無ければ errors.ErrNotFound を返す。
	FindByID(ctx context.Context, id itemvo.ItemID) (Item, error)
	ApplyLent(ctx context.Context, evt Lent) error
	ApplyReturned(ctx context.Context, evt Returned) error
}
