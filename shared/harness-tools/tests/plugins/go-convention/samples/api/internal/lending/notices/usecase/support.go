package usecase

import (
	"context"

	contract "example.com/library/internal/contracts/notice"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/tx"
)

var (
	claimTxOptions  = tx.Options{Isolation: tx.ReadCommitted, RetryOn: tx.NoRetry, MaxRetries: 0}
	recordTxOptions = tx.Options{Isolation: tx.ReadCommitted, RetryOn: tx.NoRetry, MaxRetries: 0}
)

var ErrNoticeDestinationRejected = errors.Define(errors.ErrPrecondition, "送信先が通知を拒否した")

type OverdueNoticeRequests interface {
	ListClaimable(ctx context.Context, batch contract.BatchSize) ([]contract.ClaimCandidate, error)
	Claim(ctx context.Context, relay contract.RelayID, c contract.ClaimCandidate) (contract.Claim, error)
	RecordSucceeded(ctx context.Context, claim contract.Claim) error
}

type NoticePublisher interface {
	Publish(ctx context.Context, id contract.RequestID, notice contract.Notice) error
}
