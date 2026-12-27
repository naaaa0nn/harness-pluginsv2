package usecase

import (
	"context"
	"example.com/library/internal/contracts/notice"
	"example.com/library/internal/crosscutting/tx"
)

type Outbox interface {
	Claim(ctx context.Context) (notice.Request, error)
}

type Notify struct {
	txm tx.Manager
	box Outbox
}
