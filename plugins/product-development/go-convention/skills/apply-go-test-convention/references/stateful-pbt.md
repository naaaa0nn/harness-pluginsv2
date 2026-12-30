# ステートフル PBT

実装から期待結果を計算すると、実装と同じ誤りを再現し、操作列が不変条件を破ってもテストが通る。生成した操作列の期待結果は、テスト内の独立したモデルで計算する。

## 形

- **状態**：`rapid.Check` の関数の中に、実装の集約と、モデルの状態（集合や数のような素朴な値）を並べて持つ。モデルの上限のような数は、実装の定数を読まずにモデルの値として書く。
- **操作**：`t.Repeat` の map のキーをコマンドの業務の名前にする。各操作は引数を生成して実装のコマンドを呼び、同じ引数でモデルの事前条件を評価して、受けるか拒むかが一致することを確かめる。受けたら実装とモデルの両方を次の状態へ進める。
- **生成**：モデルが拒む引数（上限ちょうど、借りていない本）も生成する。受けた操作と拒んだ操作を数え、どちらも一件以上あることを最後に確かめる。受ける側だけを生成すると、事前条件の検査を外してもテストが通る。
- **検証**：map の空のキー `""` の関数は各操作の後に走る。ここで、モデルの不変条件をそのまま Go の式にして、公開 API から取得した実装の値に当てる。あわせて、抽象化関数で実装の値をモデルの状態に対応づけ、一致することを確かめる。操作が変えないはずの値も確かめる。書き忘れた値は、気づかないうちに変わるからである。
- **変異の確認**：書いた後に一度、実装の事前条件を一つずつ外し、不変条件を確かめるテストが失敗することを見てから戻す。テストが通った場合は原因を調べる。生成した操作がその条件に届いていなければ生成を、届いているのに結果の違いを検出できていなければアサーションを直す。残る条件が同じ拒否を返すなら、[ミューテーションテストの結果の確認](verification-commands.md#ミューテーションテストの結果の確認)に従い、操作列で守りを区別する。
- **回数と再現**：既定の 100 回で回す。失敗の再現は rapid が表示した `-rapid.seed` で、試行を増やすときは `-rapid.checks` で行う。

## 反例が見つかったとき

rapid が縮小した反例（最も短い操作の列）を、業務の言葉で一つの場面にする。テストがモデルを写し間違えていたなら、テストを直す。実装がモデルと違うなら、[反例の扱い](case-table.md#反例を-bdd-と追加テストに振り分ける基準) に従う。決まりを決めた人へ返すときは、反例の列と、モデルと実装のそれぞれの結果を添える。

## 例

被験体は、貸出中の本の集合を持つ利用者で、`Borrow` と `Return` が上限と二重の貸出を拒む。不変条件 INV-01 は「貸出中の本は上限を超えず、同じ本を二重に借りない」である。

```go
package lending_test

import (
	"testing"

	"example.com/pbt/lending"
	"pgregory.net/rapid"
)

func TestNewBorrower(t *testing.T) {
	t.Parallel()
	// BDD のケースの表と、その実行はここに置く（省略）。

	t.Run("3f9a10 INV-01 貸出中の本は上限を超えず、同じ本を二重に借りない", func(t *testing.T) {
		t.Parallel()
		// 根拠: 業務の決まり「貸出の上限」と、形式のモデルの INV-01。
		const limit = 3 // モデルの上限。実装の定数を読まない
		books := []lending.BookID{lending.NewBookID(1), lending.NewBookID(2), lending.NewBookID(3), lending.NewBookID(4)}
		accepted, refused := 0, 0

		rapid.Check(t, func(t *rapid.T) {
			borrower := lending.NewBorrower()
			model := map[lending.BookID]bool{} // モデルの状態: 貸出中の本の集合

			t.Repeat(map[string]func(*rapid.T){
				"借りる": func(t *rapid.T) {
					book := rapid.SampledFrom(books).Draw(t, "book")
					next, err := borrower.Borrow(book)
					if len(model) < limit && !model[book] { // モデルの事前条件
						if err != nil {
							t.Fatalf("モデルは受けるが実装が拒んだ: %v", err)
						}
						borrower, model[book] = next, true
						accepted++
						return
					}
					if err == nil {
						t.Fatalf("モデルは拒むが実装が受けた: %v", book)
					}
					refused++
				},
				"返す": func(t *rapid.T) {
					book := rapid.SampledFrom(books).Draw(t, "book")
					next, err := borrower.Return(book)
					if model[book] {
						if err != nil {
							t.Fatalf("モデルは受けるが実装が拒んだ: %v", err)
						}
						borrower = next
						delete(model, book)
						accepted++
						return
					}
					if err == nil {
						t.Fatalf("モデルは拒むが実装が受けた: %v", book)
					}
					refused++
				},
				"": func(t *rapid.T) { // 各操作の後に走る
					got := borrower.Borrowing()
					seen := map[lending.BookID]bool{}
					for _, book := range got {
						if seen[book] || !model[book] { // INV-01 とモデルとの対応
							t.Fatalf("貸出中の本 %v がモデル %v と合わない", got, model)
						}
						seen[book] = true
					}
					if len(got) != len(model) || len(got) > limit {
						t.Fatalf("貸出中の本 %v がモデル %v と合わない", got, model)
					}
				},
			})
		})

		if accepted == 0 || refused == 0 {
			t.Fatalf("受けた操作 %d 件、拒んだ操作 %d 件。両方を生成していない", accepted, refused)
		}
	})
}
```
