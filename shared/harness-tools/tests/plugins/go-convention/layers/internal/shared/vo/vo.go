// Package vo は、どのコンテキストでも意味と条件が同じ値である。
package vo

import "example.com/library/internal/contexts/lending/domain/loan" // 指摘: shared/vo は、この domain/集約 を import しない

// MemberID は、利用者の ID である。
type MemberID struct{ v string }

var _ loan.LoanRepository
