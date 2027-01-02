package rdb

import (
	"context"
	"fmt"
	"io"
	"net"
	"slices"
	"strings"
	"uuid"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/puddle/v2"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/internal/txcontext"
)

// ExecutorFromContext は、tx が始めたトランザクションを取り出す。
func ExecutorFromContext(ctx context.Context) (Executor, error) {
	if t, ok := txcontext.From(ctx); ok {
		return t, nil
	}
	return nil, ErrNoTransaction
}

// SQLSTATE のうち、先頭二桁のクラスでなく、コードで種類を決めるものである。
var (
	conflictStates = []string{"40001", "40P01", "55P03"}
	// 08007 と 40003 は、トランザクションの結果が不明である。成否不明の印は、COMMIT を送ったかを知る tx.Manager が付ける。
	unavailableStates = []string{"08000", "08001", "08003", "08006", "08007", "40003", "57P01", "57P02", "57P03", "57P05"}
	internalStates    = []string{"08004", "3D000", "42501", "42P01", "57P04"}
)

// Translate は、PostgreSQL の失敗を、失敗の種類へ翻訳する。制約の違反は、constraints の具体エラーにする。
func Translate(ctx context.Context, err error, constraints Constraints) error {
	if ctx.Err() != nil {
		return ctx.Err()
	}
	if errors.Is(err, pgx.ErrNoRows) {
		return fmt.Errorf("%w: %w", errors.ErrNotFound, err)
	}
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok {
		if specific, ok := constraints[pgErr.ConstraintName]; ok {
			return fmt.Errorf("%w: %w", specific, err)
		}
	}
	switch state := SQLState(err); {
	case slices.Contains(conflictStates, state):
		return fmt.Errorf("%w: %w", errors.ErrConflict, err)
	case slices.Contains(unavailableStates, state), strings.HasPrefix(state, "53"):
		return fmt.Errorf("%w: %w", errors.ErrUnavailable, err)
	case slices.Contains(internalStates, state), strings.HasPrefix(state, "28"), strings.HasPrefix(state, "58"), strings.HasPrefix(state, "XX"):
		return fmt.Errorf("%w: %w", errors.ErrInternal, err)
	case state != "": // サーバーが理由を答えたが、表に無い。接続の確立の失敗でも、種類を推測しない
		return err
	case pgconn.Timeout(err):
		return fmt.Errorf("%w: %w", errors.ErrTimeout, err)
	case disconnected(err):
		return fmt.Errorf("%w: %w", errors.ErrUnavailable, err)
	}
	return err
}

// disconnected は、サーバーの答えが無いまま、接続を得られなかったか失ったかを返す。
func disconnected(err error) bool {
	_, connecting := errors.AsType[*pgconn.ConnectError](err)
	_, network := errors.AsType[*net.OpError](err) // 相手からのリセットなど
	return connecting || network || errors.Is(err, io.ErrUnexpectedEOF) || errors.Is(err, pgconn.ErrConnClosed) || errors.Is(err, puddle.ErrClosedPool)
}

// UUIDColumn は、ID を sqlc の引数の型にする。
func UUIDColumn(u uuid.UUID) pgtype.UUID { return pgtype.UUID{Bytes: u, Valid: true} }
