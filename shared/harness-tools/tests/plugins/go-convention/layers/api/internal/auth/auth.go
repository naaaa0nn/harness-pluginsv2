package auth

type Subject struct{ ID string }

type TokenVerifier interface {
	Verify(token string) (Subject, error)
}
