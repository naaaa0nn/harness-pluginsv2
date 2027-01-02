package interleave_test

import (
	"context"
	"log/slog"
	"slices"
	"testing"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/integrationtest/interleave"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

// add は、rows の行へ、この順に一ずつ足す操作である。逆の順の操作と重なると、デッドロックになる。
func add(race *interleave.Race, rows ...int) interleave.Operation {
	manager := tx.NewPostgresManager(race.Pool(), slog.New(slog.DiscardHandler))
	return func(ctx context.Context) error {
		_, err := manager.Run(ctx, tx.Options{Isolation: tx.ReadCommitted}, func(ctx context.Context) (struct{}, error) {
			q, err := rdb.ExecutorFromContext(ctx)
			if err != nil {
				return struct{}{}, err
			}
			for _, row := range rows {
				if _, err := q.Exec(ctx, "UPDATE counted SET n = n + 1 WHERE id = $1", row); err != nil {
					return struct{}{}, rdb.Translate(ctx, err, nil)
				}
			}
			return struct{}{}, nil
		})
		return err
	}
}

func TestExplore(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id, name, description string
	}{
		{
			id: "e91c01", name: "デッドロックとリトライが起きても、同じ順を、漏らさず一度ずつ試す",
			description: `Given: 二つの操作が、二つの行を逆の順に更新する
When: 総当たりを三回行う
Then: どの順でも両方が成立し、三回とも同じ順を、重ねずに試す。デッドロックが起きる順を含む`,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			var tried [3][]string
			for i := range tried {
				deadlocks := 0
				got := interleave.Explore(t, 1, func(t *testing.T, order *interleave.Order) {
					db := suite.NewDatabase(t)
					_, err := db.Reader.Exec(t.Context(), "CREATE TABLE counted (id int PRIMARY KEY, n int NOT NULL); INSERT INTO counted VALUES (0, 0), (1, 0); GRANT SELECT, UPDATE ON counted TO library_app")
					require.NoError(t, err)
					race := interleave.New(t, db)
					for _, err := range race.Follow(order, add(race, 0, 1), add(race, 1, 0)) {
						require.NoError(t, err)
					}
					if slices.Contains(race.Refusals(), "40P01") {
						deadlocks++
					}
					var counts []int32
					require.NoError(t, db.Reader.QueryRow(t.Context(), "SELECT array_agg(n) FROM counted").Scan(&counts))
					require.Equal(t, []int32{2, 2}, counts)
					tried[i] = append(tried[i], order.String())
				})
				require.Positive(t, deadlocks, "デッドロックが起きる順を試していない")
				require.Positive(t, got.Waited)
				slices.Sort(tried[i])
				require.Len(t, slices.Compact(slices.Clone(tried[i])), got.Orders, "同じ順を二度試した")
				require.Equal(t, tried[0], tried[i])
			}
		})
	}
}
