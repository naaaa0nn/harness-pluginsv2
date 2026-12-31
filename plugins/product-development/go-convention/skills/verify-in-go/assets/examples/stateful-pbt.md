# 例：DB を使わないステートフル PBT

書き方の決まりは[ステートフル PBT](../../references/stateful-pbt.md)にある。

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
