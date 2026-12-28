package auth

import (
	"example.com/library/internal/crosscutting/tx" // 指摘: 目的 は、この tx を import しない
)

type transactional struct{ txm tx.Manager }
