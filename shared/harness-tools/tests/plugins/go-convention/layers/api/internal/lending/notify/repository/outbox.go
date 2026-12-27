package repository

import (
	"context"
	"example.com/library/api/internal/lending/notify/usecase"
	"example.com/library/internal/contracts/notice"
)

type Outbox struct{}

var _ usecase.Outbox = Outbox{}

func (Outbox) Claim(context.Context) (notice.Request, error) { return notice.Request{}, nil }
