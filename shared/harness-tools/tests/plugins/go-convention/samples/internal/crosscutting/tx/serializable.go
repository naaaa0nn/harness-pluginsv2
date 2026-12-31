package tx

import (
	"context"
	"log/slog"

	"github.com/jackc/pgx/v5/pgxpool"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
)

// Serializable は、制約でも悲観ロックでも守れない決まりにだけ使う。Run と Read のどちらにも渡せる。
var Serializable = Isolation{"serializable"}

// confirm は、読んで決めた失敗を、コミットで確かめてから返す。確かめられなければ、その理由を返す。
// 書いたものだけを消し、読んだものは直列化の検査に通す。test_samples.py が、見本のマネージャーから Serializable の時だけ呼ぶようにする。
func confirm(ctx context.Context, conn *pgxpool.Conn, logger *slog.Logger, cause error) error {
	if err := finish(ctx, conn, "rollback to savepoint "+mark+"; commit"); err != nil {
		logger.LogAttrs(ctx, slog.LevelInfo, "処理の失敗を、コミットで確かめられなかった", slog.String("reason", errors.Reasons(cause)[0].Reason()))
		return rdb.Translate(ctx, err, nil)
	}
	return cause
}
