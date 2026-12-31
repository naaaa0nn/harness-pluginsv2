# 例：DB を使わないステートフル PBT

書き方の決まりは[ステートフル PBT](../../references/stateful-pbt.md)にある。

形式モデルがない貸出の例で、利用者の集約と、貸出中の蔵書を記録する小さなモデルを比べる。不変条件 INV-01 は「貸出中の蔵書は上限を超えず、同じ蔵書を二重に借りない」である。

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

	t.Run("3f9a10 INV-01 貸出中の蔵書は上限を超えず、同じ蔵書を二重に借りない", func(t *testing.T) {
		t.Parallel()
		// 根拠: 業務の決まり「貸出の上限」と「二重貸出の禁止」。
		const limit = 3 // モデルの上限。実装の定数を読まない
		items := []lending.ItemID{lending.NewItemID(1), lending.NewItemID(2), lending.NewItemID(3), lending.NewItemID(4)}
		var loansAccepted, loansRefused, returnsAccepted, returnsRefused int

		rapid.Check(t, func(t *rapid.T) {
			borrower := lending.NewBorrower()
			model := map[lending.ItemID]bool{} // モデルの状態: 貸出中の蔵書の集合

			t.Repeat(map[string]func(*rapid.T){
				"借りる": func(t *rapid.T) {
					item := rapid.SampledFrom(items).Draw(t, "item")
					next, err := borrower.Borrow(item)
					if len(model) < limit && !model[item] { // モデルの事前条件
						if err != nil {
							t.Fatalf("モデルは受けるが実装が拒んだ: %v", err)
						}
						borrower, model[item] = next, true
						loansAccepted++
						return
					}
					if err == nil {
						t.Fatalf("モデルは拒むが実装が受けた: %v", item)
					}
					loansRefused++
				},
				"返す": func(t *rapid.T) {
					item := rapid.SampledFrom(items).Draw(t, "item")
					next, err := borrower.Return(item)
					if model[item] {
						if err != nil {
							t.Fatalf("モデルは受けるが実装が拒んだ: %v", err)
						}
						borrower = next
						delete(model, item)
						returnsAccepted++
						return
					}
					if err == nil {
						t.Fatalf("モデルは拒むが実装が受けた: %v", item)
					}
					returnsRefused++
				},
				"": func(t *rapid.T) { // 各操作の後に走る
					got := borrower.Borrowing()
					seen := map[lending.ItemID]bool{}
					for _, item := range got {
						if seen[item] || !model[item] { // INV-01 とモデルとの対応
							t.Fatalf("貸出中の蔵書 %v がモデル %v と合わない", got, model)
						}
						seen[item] = true
					}
					if len(got) != len(model) || len(got) > limit {
						t.Fatalf("貸出中の蔵書 %v がモデル %v と合わない", got, model)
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
