package tx

import (
	"context"
)

type Manager interface {
	Run(ctx context.Context, fn func(context.Context) error) error
}

type ReadManager interface {
	Read(ctx context.Context, fn func(context.Context) error) error
}
