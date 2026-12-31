package member

import (
	"context"

	"example.com/library/internal/contexts/lending/domain/vo"
)

// Repository は、利用者を読む。
type Repository interface {
	// FindByID は、利用者をロックして返す。登録が無ければ errors.ErrNotFound を返す。
	// 蔵書を貸す操作は、どれも先にこれを呼ぶ。だから、返した冊数は、コミットまで増えない。
	FindByID(ctx context.Context, id vo.MemberID) (Member, error)
}
