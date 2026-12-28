package identity

import (
	"example.com/library/api/internal/auth"
	"example.com/library/internal/shared/vo"
)

type Verifier struct{}

var _ auth.TokenVerifier = Verifier{}

func (Verifier) Verify(token string) (vo.UserID, error) { return vo.NewUserID(token) }
