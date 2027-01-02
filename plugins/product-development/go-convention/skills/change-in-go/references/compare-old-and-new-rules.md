# 新旧の判定を並べ、答えが変わる場面を列挙する

**変更前の判定を `_test.go` に写し、同じ場面を新旧に与えて、答えが違う場面をすべて比べる。** 新しい期待結果のテストは、変えるつもりの無かった場面を見ない。

次の例では、全員五冊までの上限を、学生だけ十冊に変える。`intended` は、新しいコードを見ずに、合意した文から書く。

```go
func TestMembershipLoanLimitChange(t *testing.T) {
	t.Parallel()
	t.Run("a3f972 学生が五冊から九冊を借りている場面だけ答えが変わる", func(t *testing.T) {
		t.Parallel()
		before := func(held int) bool { return held < 5 }
		intended := func(membership vo.Membership, held int) bool {
			return membership == vo.MembershipStudent && held >= 5 && held <= 9
		}

		for _, membership := range []vo.Membership{vo.MembershipGeneral, vo.MembershipStudent} {
			limit, err := membership.LoanLimit()
			require.NoError(t, err)
			for held := range 12 {
				changed := before(held) != (held < limit)
				assert.Equal(t, intended(membership, held), changed, "%s、%d 冊を借りている", membership.Value(), held)
			}
		}
	})
}
```

- **新しい判定は、本番の関数を呼ぶ。** テストに写すのは変更前だけにする。例は上限だけを比べるが、判定全体が変わるなら、本番のコマンドを呼んで比べる。
- **新しい判定に書き間違いを一つ入れ、意図しない変化として出ることを確かめる。** 確かめたら元に戻す。
- **断る理由も変わるなら、`bool` でなく、断る理由のエラーを比べる。** 上限を変えると、上限と貸出中が重なる場面で、先に返す理由が変わることがある。
- **場面が多くて数え上げられないなら、`rapid.Check` で値を生成する。** 答えが変わった件数を数え、0 件なら失敗にする。先の操作で答えが変わるなら、同じ操作列を新旧に与え、最初に答えが分かれた手を出す。
- **種類を足したら、上の一覧にも足す。** `closedtypes` が見るのは `switch` と対応表で、テストのスライスの書き漏れは見ない。
- **新しい判定へ全部切り替え、切り戻す必要も無くなったら、このテストを消す。** 通常のケース表とは別の関数に置く。変更前の判定を残すと、次の変更で古い決まりに合わせることになる。新しい境目は、通常のケース表に残す。

意図しない変化が出たら、合意を直すか実装を直すかを、業務を決める人に一件を見せて決めてもらう。`intended` を結果に合わせて広げない。
