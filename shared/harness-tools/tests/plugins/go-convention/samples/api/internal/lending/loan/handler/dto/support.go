package dto

import "example.com/library/internal/crosscutting/errors"

var ErrUnknownAvailability = errors.Define(errors.ErrInternal, "unknown_availability", "知らない貸出可否")
