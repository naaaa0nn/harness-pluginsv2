package repository

import (
	"context"
	"example.com/library/internal/contexts/lending/usecase/procedure/notify"
	"example.com/library/internal/contracts/notice"
)

type Outbox struct{}

var _ notify.Outbox = Outbox{}

func (Outbox) Claim(context.Context) (notice.Request, error) { return notice.Request{}, nil }
