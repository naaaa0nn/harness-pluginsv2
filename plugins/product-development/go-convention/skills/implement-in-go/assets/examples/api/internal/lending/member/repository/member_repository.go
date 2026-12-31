// Package repository は、利用者を PostgreSQL から復元する。
package repository

import (
	"context"

	"example.com/library/api/internal/lending/member/domain"
	membervo "example.com/library/api/internal/lending/member/domain/vo"
	"example.com/library/api/internal/lending/member/repository/sqlcgen"
	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/shared/vo"
)

// MemberRepository は、利用者を PostgreSQL から復元する。
type MemberRepository struct{}

func NewMemberRepository() *MemberRepository { return &MemberRepository{} }

var _ domain.MemberRepository = (*MemberRepository)(nil)

// FindByID は、利用者の行をロックしてから、借りている冊数を数える。借りられるかは判断しない。
func (r *MemberRepository) FindByID(ctx context.Context, id vo.MemberID) (domain.Member, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return domain.Member{}, err
	}
	q := sqlcgen.New(executor)
	// ロックと集計を一つの SQL 文にすると、待った後も、待つ前の冊数が返る。
	if _, err := q.LockMember(ctx, rdb.UUIDColumn(id.Value())); err != nil {
		return domain.Member{}, rdb.Translate(ctx, err, nil)
	}
	count, err := q.FindLentCount(ctx, rdb.UUIDColumn(id.Value()))
	if err != nil {
		return domain.Member{}, rdb.Translate(ctx, err, nil)
	}
	lent, err := membervo.NewLentCount(int(count))
	if err != nil {
		return domain.Member{}, errors.With(errors.Stored(err, "restore_lent_count"), "member_id", id.String())
	}
	return domain.Restore(id, lent), nil
}
