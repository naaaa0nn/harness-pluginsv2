package auth

import (
	"example.com/library/internal/shared/vo"
)

type TokenVerifier interface {
	Verify(token string) (vo.UserNo, error)
}
