// Package item は、蔵書の集約と、そのリポジトリの interface である。
package item

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/event"
	sharedvo "example.com/library/internal/shared/vo"
)

// Repository は、蔵書を読み、蔵書に起きたことを保存する。貸出と、その出来事を書くのは、この interface の実装だけにする。
type Repository interface {
	// FindByID は、無ければ errors.ErrNotFound を返す。
	FindByID(ctx context.Context, id sharedvo.ItemID) (Item, error)
	// ApplyLent は、読んだ後に別の人へ貸されていたら ErrItemOnLoan を返す。
	ApplyLent(ctx context.Context, evt event.ItemLentEvent) error
	// ApplyReturned は、読んだ後に返されていたら ErrItemChanged を返す。
	ApplyReturned(ctx context.Context, evt event.ItemReturnedEvent) error
}
