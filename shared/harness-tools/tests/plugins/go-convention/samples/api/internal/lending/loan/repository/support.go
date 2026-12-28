// Package repository は、貸出の永続化ポートを満たす。
package repository

import (
	"example.com/library/api/internal/lending/loan/domain"
	"example.com/library/internal/crosscutting/clock"
)

type LoanRepository struct{ clock clock.Clock }

func NewLoanRepository(c clock.Clock) *LoanRepository { return &LoanRepository{clock: c} }

var _ domain.LoanRepository = (*LoanRepository)(nil)
