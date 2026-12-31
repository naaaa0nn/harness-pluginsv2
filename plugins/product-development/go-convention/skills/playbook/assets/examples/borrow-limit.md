# 例：一人10冊までを、型から競合のテストまで通す

[図書館の貸出](../../../implement-in-go/assets/examples/docs/lending/問題設定.md)の「一人が同時に借りられるのは10冊まで」を、工程 1 から 7 まで通す。コードは工程ごとの要点だけを示す。全体は、動く Go プロジェクトの[読み方](../../../implement-in-go/assets/examples/docs/実装の読み方.md)からたどれる。

Go 1.27.3 と PostgreSQL 18 のコンテナで動かした。貸出上限の判定や排他制御などを一つずつ変更し、実際に失敗したテストの出力から該当する行を抜き出した。

## 1. 決まりを一文で言う

**貸出が成立する時、その利用者が借りている蔵書は、その一冊を含めて10冊以下である。**

| 場面 | 結果 |
|---|---|
| 9冊借りている利用者が借りる | 成立し、10冊になる |
| 10冊借りている利用者が借りる | 断る。理由は `ErrLoanLimit` |
| 9冊借りている利用者が、二台の貸出機で同時に借りる | 片方だけが成立する |

三つ目は、二つの貸出要求が同じ冊数を読んで個別に判定すると、片方だけが成立することを保証できない。同時の操作で結果が変わる決まりなので、型を書く前に[形式検証](../../../implement-in-go/assets/examples/docs/lending/形式検証/貸出の形式検証.md)をする。冊数を確かめ直さずに確定すると11冊になることと、確かめ直すことと残すことを分けても11冊になることが、反例で分かる。工程 3 と 4 で、この二つを守る方法を選ぶ。

## 2. 型とドメインの判断

冊数は一冊の蔵書だけでは分からないので、上限は蔵書 `Item` でなく借り手 `Borrower` が判断する。境界の両側を先に書く。11冊借りている記録は、たとえば上限を下げる前の貸出が残っていると起こりうる。復元できて、次の貸出だけを断る。

| ケース | 借りている冊数 | 期待 |
|---|---|---|
| BDD-LENDING-002 | 9 | `ItemBorrowedEvent` が返る |
| BDD-LENDING-003 | 10 | `ErrLoanLimit` |
| a81f30 | 11 | `ErrLoanLimit` |

判定の無い `Borrow` で、003 と a81f30 が落ちる。拒否の順を見る PBT も落ちる。

```text
--- FAIL: TestBorrowerBorrow/BDD-LENDING-003_10冊借りている利用者は、11冊目を借りられない
    Error: Expected error with "借りられる冊数の上限に達した" in chain but got nil.
```

冊数は、復元の時に受け取った「貸出中の期限」の数で数え、DB を読まない。入力の確認と、延滞、貸出停止の判断は、ここでは省く。見本では、どれも上限より先に断る。

```go
const loanLimit = 10

// Borrow は、もう一冊借りる。
func (b Borrower) Borrow(item sharedvo.ItemID, at vo.LentAt) (event.Borrowed, error) {
	if len(b.dues) >= loanLimit { // dues は、返していない貸出の期限
		return event.Borrowed{}, ErrLoanLimit
	}
	return event.NewBorrowed(b.id, item, at), nil
}
```

蔵書の `Lend` は、この `ItemBorrowedEvent` を引数に取る。渡し忘れた貸出は、コンパイルを通らない。ゼロ値と、別の蔵書のイベントは、`Lend` が断る。`ItemBorrowedEvent` は保存せず、残すのは `Lend` が返す `ItemLentEvent` だけである。

## 3. DB の守りと保存

冊数は、この貸出が書き換えない、ほかの貸出の行で決まる。だから、利用者（リソースの `member`）の行をロックしてから、別の SQL 文で、貸出中の期限と、貸出停止の最後の日を読む。この二つは一つの文で読む。

```sql
-- name: LockMember :one
SELECT member_id FROM member WHERE member_id = $1 FOR UPDATE;

-- name: ListBorrowerHistory :many
SELECT l.item_id, l.loan_no, l.member_id, l.lent_at, l.due_on, r.returned_at, p.last_day
FROM loan l LEFT JOIN loan_return r USING (item_id, loan_no) LEFT JOIN loan_penalty p USING (item_id, loan_no)
WHERE l.member_id = $1
ORDER BY l.item_id, l.loan_no;
```

`BorrowerRepository.FindByID` は、この二つを順に呼んで `Borrower` を復元し、断らない。冊数を増やすどの経路も、先に `LockMember` を呼ぶ。

保存のテストは、書いた後の全行を読む。`ApplyLent` は、ロングタームイベントの `loan` を貸出中で足し、イベントの `item_lent` に貸した日時と期限を残す。`item_lent` への書き込みを抜くと、制約には当たらず、行の比較で落ちた。

```text
--- FAIL: TestItemRepositoryApply/4b7d01_貸すと、貸したことが残る
```

## 4. usecase とトランザクション

利用者が借り、蔵書を貸し、保存するまでを、一つの `Run` に置く。

```go
// borrowTxOptions は、「一人10冊まで」を守る。borrowers.FindByID が利用者の行をロックしてから履歴を読むので、
// 同じ利用者が借りる操作は一つずつ進む。待った後に最新の履歴を読むため、READ COMMITTED にする。
var borrowTxOptions = tx.Options{Isolation: tx.ReadCommitted}

lentAt := vo.NewLentAt(u.clock.Now()) // 時刻は、Run の前に一度だけ決める
_, err := u.tx.Run(ctx, borrowTxOptions, func(ctx context.Context) (struct{}, error) {
	borrower, err := u.borrowers.FindByID(ctx, input.Member) // 先にロックする
	if err != nil {
		return struct{}{}, err
	}
	borrowed, err := borrower.Borrow(input.Item, lentAt)
	if err != nil {
		return struct{}{}, err
	}
	item, err := u.items.FindByID(ctx, input.Item)
	if err != nil {
		return struct{}{}, err
	}
	lent, err := item.Lend(borrowed)
	if err != nil {
		return struct{}{}, err
	}
	return struct{}{}, u.items.ApplyLent(ctx, lent)
})
```

`borrowers.FindByID` を `Run` の外で呼ぶと、接続プールで代わりに読むことはせず、エラーを返した。

```text
Error: Received unexpected error:
       コンテキストにトランザクションが無い
```

この例の貸出は、冪等キーを受けない。応答が消えた時は、`errors.ConfirmBy` の文面で、借りている蔵書の一覧を確かめてもらう。一覧に無ければ、もう一度借りてもらってよい。先の貸出が後から成立していても、同じ蔵書の二度目は断り、二重には貸さない。断る理由は「貸出中」とは限らず、10冊目だったなら「上限」になる。だから、断られたら、理由によらず一覧をもう一度見てもらう。再送を受けるなら、キーも同じ `Run` に入れる。

## 5. 入口

handler は、変換して usecase を呼び、エラーをそのまま返す。テストは、本番と同じ `app.NewMux` を `httptest` に載せ、生成したクライアントで呼ぶ。

| 要求 | 確かめた応答 |
|---|---|
| 空きの蔵書を借りる | 成立する。続けて `ListMyItems` を呼ぶと、その蔵書が期限 2026-10-15 で載る |
| 貸出中の蔵書を借りる | `FailedPrecondition`、理由コードは `item_on_loan` |
| トークンが無い | `Unauthenticated` |

上限の拒否も同じ変換を通るので、入口では繰り返さない。

認証の interceptor を組み立てから外すと、主体を得られず、正しい要求も断られて落ちた。方針の表から一つの Procedure を消すと、登録の前の `CheckPolicies` が「手続きの方針が無い」を返した。

## 6. 二台から同時に借りる

9冊借りている利用者で、先の操作を借り手を読んだ直後に止め、後の操作を走らせる。後の操作が先の操作のロックを待ったことを、別の接続で見てから、先の操作を進める。

```go
first := borrow(0, held)
integrationtest.Receive(t, ctx, "先の操作が借り手を読んだ", held.Arrived)
second := borrow(1, nil)
integrationtest.WaitBlocked(t, ctx, observer,
	integrationtest.Receive(t, ctx, "待つ側の PID", pids[1]), integrationtest.Receive(t, ctx, "ロックを持つ側の PID", pids[0]), second)
close(held.Proceed)

require.NoError(t, integrationtest.Receive(t, ctx, "先の操作の応答", first).Err)
rejected := integrationtest.Receive(t, ctx, "後の操作の応答", second)
// 別の接続で、確定した冊数を count に読む。
require.Equal(t, 10, count, "確定した冊数")
require.ErrorIs(t, rejected.Err, borrower.ErrLoanLimit)
```

`borrow` は、本番のコンストラクタで組んだ `BorrowItemUsecase` を呼ぶ。包むのは `BorrowerRepository` だけで、接続の PID を知らせ、読んだ後に止める。SQL と判定は本物が行う。`-race -shuffle=on -count=30` でも通った。

## 7. 守りを外して赤を見る

一つずつ壊し、落ちたら戻した。

| 壊した所 | 落ちたテストと出力 |
|---|---|
| `>= loanLimit` を `> loanLimit` にする | `TestBorrowerBorrow` の BDD-LENDING-003 と PBT、usecase の b6e205 と BDD-LENDING-005、操作列のテスト、`TestBorrowItemKeepsLimitWhenConcurrent`。11冊の記録は、壊しても断られる |
| `FOR UPDATE` を外す | `TestBorrowItemKeepsLimitWhenConcurrent` と、延滞の返却と貸出を重ねる `TestBorrowItemRefusesOverdueBorrowerWhenReturnedTogether` の b6e2c1、b6e2c2。どれも「ロックを待たずに完了」。ほかのテストは通る |
| 履歴を読んでからロックする | 同じ三件。冊数は `expected: 10`、`actual: 11`。b6e2c1 は罰則期間、b6e2c2 は「先に変わった」で断るはずが、返却の前の履歴で判断し、どちらも延滞で断る |
| 上限の判断と保存を、別々の `Run` にする | `TestBorrowItemKeepsLimitWhenConcurrent` だけ。`expected: 10`、`actual: 11` |
| 分離レベルを `RepeatableRead` に上げる | 履歴を読んでからロックする時と同じ |

最後の行は、分離レベルを上げれば安全になるとは限らないことを示す。待った後も、待つ前のスナップショットの記録を読むからである。

この例が示すのは、二つの貸出が重なった時までである。同じロックを通らずに `loan` へ書く経路があれば、10冊は守れない。
