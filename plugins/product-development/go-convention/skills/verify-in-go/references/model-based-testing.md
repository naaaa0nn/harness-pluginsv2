# 形式モデルのトレースを Go で実行し、期待結果と比べる

**形式モデルが書き出した期待結果を、ドメインの公開操作の結果と一手ずつ比べる。** 保存値から始まるトレースは、リポジトリが使う `Restore<状態名>` で復元する。生成直後の状態を表すトレースは本番の生成関数から始める。次の操作には実装が返した次状態を渡す。拒否されたら具体エラーの種類と理由コード、結果のゼロ値、元の状態を確かめる。モデルの期待状態も観測値と直接比べる。

実行する処理は `testing` と既存のアサーションで書ける。モデルごとの出力を、初期状態、操作名と引数、受理・拒否と理由、操作後の状態を持つ同じ形にそろえる。トレースを実行するサブテストは既存の BDD ケースの後に置き、生成した個々のトレースに BDD の ID を割り当てない。どのモデルのどの一手で違ったかが分かるようにする。

次の例では、貸出と返却のトレースを `testdata/traces.json` に保存する。各トレースの `source` は出力したモデルの識別子で、`start` と `held` は、それぞれ初期状態と各操作後の状態で貸出中の本の番号を表す。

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
				Book     int    `json:"book"`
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
			require.ElementsMatch(t, trace.Start, borrower.BorrowedBookNumbers())
			for j, step := range trace.Steps {
				where := fmt.Sprintf("%s トレース %d の %d 手目", trace.Source, i+1, j+1)
				require.NotNil(t, step.Accepted, where)
				book, err := lending.NewBookID(step.Book)
				require.NoError(t, err, where)

				var next lending.Borrower
				switch step.Op {
				case "Borrow":
					result, opErr := borrower.Borrow(book)
					next, err = result.Next, opErr
					if !*step.Accepted {
						require.Zero(t, result, where)
					}
				case "Return":
					result, opErr := borrower.Return(book)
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
				require.ElementsMatch(t, step.Held, borrower.BorrowedBookNumbers(), where)
			}
		}
	})
}
```

保存したトレースは通常の `go test` で毎回すべて使う。CI ではモデルから同じ出力を再生成し、Git にあるトレースと一致するかを確かめる。トレースの入力が欠けているか、トレースが 0 件なら、テストを失敗とする。

## リポジトリでは PostgreSQL を通して実行する

一覧や検索の条件・並び順は、読み取りの契約からテストする。保存と復元が状態遷移に影響するリポジトリのテストでは、形式モデルのトレースを実行する。[テスト用の DB](database-tests.md)の dockertest で本番と同じ PostgreSQL とマイグレーションを用意し、ケースごとに別の ID で初期状態を作る。二つの集約が協力する操作では、同じ再生を usecase のテストに置く。[全部の層の見本](../../implement-in-go/SKILL.md#頼まれた仕事の入口)の `borrow_item_test.go` は、`tools/traces` が Quint から書き出した操作列を、usecase から PostgreSQL まで通して再生する。

1. **保存と復元を経た結果が、ドメインのテストと同じ期待結果に一致するか確かめる。** DB から集約を読み、公開コマンドを実行し、成立した結果を保存してコミットする。別の接続で読み直した状態をモデルの出力と比べる。拒否の種類と理由コード、状態が変わらないことも見る。保存漏れや、行から違う状態へ復元する誤りを検出できる。
2. **モデルが読み取りと保存を別々の操作として表す場合は、モデルが示す順序でそれらを実行する。** 「A が読む → B が読む → A が保存 → B が保存」のような各手を、順番どおり本物の DB に対して起こす。操作ごとに、読んだ集約と `version` を別々に持つ。各保存の結果と、別の接続で読んだ行をモデルの期待と比べる。古い `version` で保存できてしまう誤りを検出できる。

保存の結果は成功、業務上の拒否、競合を別々に数える。結果の種類ごとに、その結果を想定したトレースで一度も観測できなければ、テストを失敗とする。インフラのエラーや未対応の操作を、業務上の拒否や競合として数えない。

順番どおりの実行で確かめる範囲は、各操作で観測した結果とモデルの期待結果の一致に限る。トランザクションの途中のロック待ちや分離レベルに依存する割り込みは、[PostgreSQL の同時実行テスト](concurrency-tests.md)で起こす。
