package dto

import "example.com/library/internal/crosscutting/errors"

var ErrUnknownAvailability = errors.Define(errors.ErrUnclassified, "知らない貸出可否")
