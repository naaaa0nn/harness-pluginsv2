// Package authorization は、手続きが求める主体を確かめる。
package authorization

import (
	"context"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/shared/vo"
)

type Actor struct{ user vo.UserID }

func NewActor(user vo.UserID) Actor { return Actor{user} }
func (a Actor) UserID() vo.UserID   { return a.user }

type actorKey struct{}

func WithActor(ctx context.Context, a Actor) context.Context {
	return context.WithValue(ctx, actorKey{}, a)
}

func RequireActor(ctx context.Context) (Actor, error) {
	a, ok := ctx.Value(actorKey{}).(Actor)
	if !ok {
		return Actor{}, errors.ErrUnauthenticated
	}
	return a, nil
}
