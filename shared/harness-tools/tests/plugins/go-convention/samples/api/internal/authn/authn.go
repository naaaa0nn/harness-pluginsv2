// Package authn は、要求の主体を確認する。
package authn

import (
	"context"
	"net/http"

	"example.com/library/internal/crosscutting/errors"
)

type Subject struct{ id string }

func UserSubject(id string) Subject  { return Subject{id} }
func (s Subject) InternalID() string { return s.id }

type subjectKey struct{}

func WithSubject(ctx context.Context, s Subject) context.Context {
	return context.WithValue(ctx, subjectKey{}, s)
}

func SubjectFromContext(ctx context.Context) (Subject, bool) {
	s, ok := ctx.Value(subjectKey{}).(Subject)
	return s, ok
}

type TokenVerifier interface {
	Verify(ctx context.Context, header http.Header) (Subject, error)
}

// Verifier は、発行者の鍵でトークンを検証する。見本では、いつも拒む。
type Verifier struct{ issuer string }

func NewVerifier(issuer string) *Verifier { return &Verifier{issuer: issuer} }

func (*Verifier) Verify(context.Context, http.Header) (Subject, error) {
	return Subject{}, errors.ErrUnauthenticated
}
