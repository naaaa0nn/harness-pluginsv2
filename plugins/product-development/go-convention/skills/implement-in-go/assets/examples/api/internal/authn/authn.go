// Package authn は、要求の主体を確認する。
package authn

import (
	"context"
	"net/http"

	"example.com/library/internal/crosscutting/errors"
)

// Subject は、認証で確かめた主体である。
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

// TokenVerifier は、Authorization ヘッダーのトークンを検証する。
type TokenVerifier interface {
	Verify(ctx context.Context, header http.Header) (Subject, error)
}

// RejectAll は、どのトークンも拒む。トークンの発行者を決めたら、発行者の鍵で検証する TokenVerifier に置き換える。
type RejectAll struct{}

func NewRejectAll() RejectAll { return RejectAll{} }

func (RejectAll) Verify(context.Context, http.Header) (Subject, error) {
	return Subject{}, errors.ErrUnauthenticated
}
