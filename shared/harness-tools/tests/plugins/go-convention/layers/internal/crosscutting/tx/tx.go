package tx

import (
	"context"
)

type Manager interface {
	Run(ctx context.Context, fn func(context.Context) error) error
}
