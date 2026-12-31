// Package authorization は、手続きが求める主体を確かめる。
package authorization

import (
	"context"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/shared/vo"
)

// Actor は、操作を行う利用者カードの持ち主である。
type Actor struct{ member vo.MemberID }

func NewActor(member vo.MemberID) Actor { return Actor{member} }
func (a Actor) MemberID() vo.MemberID   { return a.member }

type actorKey struct{}

func WithActor(ctx context.Context, a Actor) context.Context {
	return context.WithValue(ctx, actorKey{}, a)
}

// RequireActor は、認可の interceptor が解決した主体を返す。無ければ拒む。
func RequireActor(ctx context.Context) (Actor, error) {
	a, ok := ctx.Value(actorKey{}).(Actor)
	if !ok {
		return Actor{}, errors.ErrUnauthenticated
	}
	return a, nil
}
