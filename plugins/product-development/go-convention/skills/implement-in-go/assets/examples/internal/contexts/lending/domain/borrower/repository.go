package borrower

import (
	"context"

	sharedvo "example.com/library/internal/shared/vo"
)

// Repository は、借り手を読む。
type Repository interface {
	// FindByID は、利用者をロックし、起きたことから復元した借り手を返す。登録が無ければ errors.ErrNotFound を返す。
	// 蔵書を貸す操作は、どれも先にこれを呼ぶ。だから、返した借り手の貸出は、コミットまで増えない。
	// 返却はロックしない。延滞の返却が先に確定すれば、罰則期間か先に変わったことで、後なら延滞で断るので、どちらの順でも貸さない。
	FindByID(ctx context.Context, id sharedvo.MemberID) (Borrower, error)
}
