package book

import "example.com/library/internal/contexts/lending/domain/event"

func Restore(history []event.Lent) int { return len(history) }
