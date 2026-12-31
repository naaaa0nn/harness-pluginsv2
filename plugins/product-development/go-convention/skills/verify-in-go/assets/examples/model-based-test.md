# 例：形式モデルのトレースを、ドメインの公開操作で再生する

書き方の決まりは[モデルベーステスト](../../references/model-based-testing.md)にある。

この例では、貸出と返却のトレースを `testdata/traces.json` に保存する。各トレースの `source` は出力したモデルの識別子で、`start` と `held` は、それぞれ初期状態と各操作後の状態で貸出中の蔵書の番号を表す。

```go
package lending_test

import (
	"encoding/json/v2"
	"fmt"
	"os"
	"testing"

	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/lending"
)

func TestRestoreBorrower(t *testing.T) {
	t.Parallel()
	// 復元の BDD ケースはここで先に実行する（省略）。
	t.Run("7d4ca1 貸出と返却のトレースを実行する", func(t *testing.T) {
		t.Parallel()
		raw, err := os.ReadFile("testdata/traces.json")
		require.NoError(t, err)
		var traces []struct {
			Source string `json:"source"`
			Start  []int  `json:"start"`
			Steps  []struct {
				Op       string `json:"op"`
				Item     int    `json:"item"`
				Accepted *bool  `json:"accepted"`
				Reason   string `json:"reason"`
				Held     []int  `json:"held"`
			} `json:"steps"`
		}
		require.NoError(t, json.Unmarshal(raw, &traces))
		require.NotEmpty(t, traces)
		refusals := map[string]struct {
			err  error
			kind errors.Kind
		}{
			"already_borrowed":   {lending.ErrAlreadyBorrowed, errors.ErrAlreadyExists},
			"loan_limit_reached": {lending.ErrLoanLimitReached, errors.ErrPrecondition},
			"not_borrowed":       {lending.ErrNotBorrowed, errors.ErrPrecondition},
		}
		for i, trace := range traces {
			require.NotEmpty(t, trace.Steps, "トレース %d", i+1)
			borrower, err := lending.RestoreBorrower(trace.Start)
			require.NoError(t, err, "トレース %d の初期状態", i+1)
			require.ElementsMatch(t, trace.Start, borrower.BorrowedItemNumbers())
			for j, step := range trace.Steps {
				where := fmt.Sprintf("%s トレース %d の %d 手目", trace.Source, i+1, j+1)
				require.NotNil(t, step.Accepted, where)
				item, err := lending.NewItemID(step.Item)
				require.NoError(t, err, where)

				var next lending.Borrower
				switch step.Op {
				case "Borrow":
					result, opErr := borrower.Borrow(item)
					next, err = result.Next, opErr
					if !*step.Accepted {
						require.Zero(t, result, where)
					}
				case "Return":
					result, opErr := borrower.Return(item)
					next, err = result.Next, opErr
					if !*step.Accepted {
						require.Zero(t, result, where)
					}
				default:
					t.Fatalf("%s。未対応の操作 %q", where, step.Op)
				}
				if *step.Accepted {
					require.Empty(t, step.Reason, where)
					require.NoError(t, err, where)
					require.NotNil(t, next, where)
					borrower = next
				} else {
					want, ok := refusals[step.Reason]
					require.True(t, ok, "%s。不明な拒否理由 %q", where, step.Reason)
					require.ErrorIs(t, err, want.err, where)
					reasons := errors.Reasons(err)
					require.Len(t, reasons, 1, where)
					require.Equal(t, want.kind, reasons[0].Kind(), where)
					require.Equal(t, step.Reason, reasons[0].Reason(), where)
				}
				require.ElementsMatch(t, step.Held, borrower.BorrowedItemNumbers(), where)
			}
		}
	})
}
```
