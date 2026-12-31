# ステートフル PBT

**形式モデルがある決まりでは、[モデルベーステスト](model-based-testing.md)で期待結果を比べ、ステートフル PBT でモデルの範囲外にある反例を探す。** 大きな値、長い列、モデルにない内部状態に届く列を生成し、拒否しても状態が変わらないといった性質を確かめる。形式モデルがない決まりで各操作の結果を比べるなら、実装の定数や判定に依存しない小さなモデルをテストに置く。

## 公開コマンドの列を生成し、操作ごとに結果と状態を確かめる

- `rapid.Check` の中で集約を作り、`t.Repeat` で**公開コマンドを呼ぶ**。小さなモデルと比べる場合は同じ引数でモデルも進め、各手の結果と状態を比べる。
- **操作ごとに受理・拒否を数え、必要な結果が 0 件なら失敗させる。** 返却を成功させるには、貸出中の本からも引数を選ぶ。借りていない本の返却や、上限に達したときの貸出も生成する。長い履歴を狙うなら、列の長さに加え、狙った操作の受理が目標回数に達したかも確かめる。
- **各操作の後で、公開 API から得た値を確かめる。** 不変条件と、操作が変えない値は、`t.Repeat` に渡す map のキー `""` に検査関数を登録して確かめる。受理後の変化も見る。すべて拒否する実装でも、不変条件だけなら守れる場合がある。
- **実装に違反を一つ入れ、テストが失敗することを見てから戻す。** 対象の状態や操作に届かなければ生成を、届いても違いが出なければアサーションを見直す。変更していない処理や制約が同じ拒否を返すなら、[ミューテーションテストの結果の確認](verification-commands.md#ミューテーションテストの結果の確認)に従い、変更した処理や制約だけが違反を防ぐ場面を操作列で作る。
- 既定の 100 回で回す。失敗の再現は rapid が表示した `-rapid.seed` で、試行を増やすときは `-rapid.checks` で行う。

## 反例が見つかったとき

**コードを直す前に、rapid が縮小した操作列を形式モデルで再生する。** Go では試行ごとに初期状態と操作列を作り直し、各手の操作名、引数、観測した結果・理由コード・状態を蓄積する。検査が失敗と判定したら、その列を JSON などに書き出してから失敗を報告する。縮小中も、失敗した候補の操作列で同じ出力先を上書きするようにテストを書き、縮小後の操作列と rapid が表示した再現用のシードを記録する。並行するテストには別々の出力先を渡す。

DB で起きた失敗では、読み取りと保存の実際の順序も記録する。探索的テストや本番の一件も、観測を操作列に直せれば同じ手順に載せる。値の組み合わせだけを変える PBT では、失敗した操作一つを操作列として記録し、同じ手順で判定する。

| モデルでの再生 | 直す所 |
|---|---|
| 観測した結果を認めない | 決まりの文と照らして、実装の誤りかモデルの書き間違いかを分ける |
| 結果を認めるが、業務で困る | 決める人に返す。決まりが変わったらモデルを直し、形式検証、期待結果の再生成、実装の修正を行う |
| 操作や値を表せない | モデルの範囲を広げるか、PBT や実物の DB で扱うかを決め、理由を残す |

形式モデルが無ければ、決まりの文に照らして判定する。観測に合わせてモデルの条件や決まりを緩めない。修正後は、合意した決まりから期待結果を決め、[反例の扱い](case-table.md#反例を-bdd-と追加テストに振り分ける基準)に従い、縮めた列を回帰テストに残す。

## 例

DB を通し、失敗した操作列をモデルで再生できる形で出力する例は、[全部の層の見本](../../implement-in-go/SKILL.md#頼まれた仕事の入口)の `borrow_item_test.go` にある。次は、DB を使わない例である。

形式モデルがない貸出の例で、利用者の集約と、貸出中の本を記録する小さなモデルを比べる。不変条件 INV-01 は「貸出中の本は上限を超えず、同じ本を二重に借りない」である。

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
		// 根拠: 業務の決まり「貸出の上限」と「二重貸出の禁止」。
		const limit = 3 // モデルの上限。実装の定数を読まない
		books := []lending.BookID{lending.NewBookID(1), lending.NewBookID(2), lending.NewBookID(3), lending.NewBookID(4)}
		var loansAccepted, loansRefused, returnsAccepted, returnsRefused int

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
						loansAccepted++
						return
					}
					if err == nil {
						t.Fatalf("モデルは拒むが実装が受けた: %v", book)
					}
					loansRefused++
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
						returnsAccepted++
						return
					}
					if err == nil {
						t.Fatalf("モデルは拒むが実装が受けた: %v", book)
					}
					returnsRefused++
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

		if loansAccepted == 0 || loansRefused == 0 || returnsAccepted == 0 || returnsRefused == 0 {
			t.Fatalf("貸出は受理 %d 件、拒否 %d 件。返却は受理 %d 件、拒否 %d 件",
				loansAccepted, loansRefused, returnsAccepted, returnsRefused)
		}
	})
}
```
