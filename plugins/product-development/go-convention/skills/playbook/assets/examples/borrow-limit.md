# 例：一人五冊までを、型から競合のテストまで通す

図書館の貸出で、「未返却は一人五冊まで」を工程 1 から 7 まで通す。コードは工程ごとの要点だけを示す。省いた所は、[実装の入口](../../../implement-in-go/SKILL.md#頼まれた仕事の入口)と[検証の入口](../../../verify-in-go/SKILL.md#頼まれ方から探す)の貸出の例にある。

一つの Go の module に組み、Go 1.27.3 と PostgreSQL 18 のコンテナで動かした。貸出上限の判定や排他制御などを一つずつ変更し、実際に失敗したテストの出力から該当する行を抜き出した。

**この例では、形式検証をしていない。** 次の三つ目の場面のように、同時の操作で結果が変わる決まりなので、本来は型を書く前に[形式検証](../../../verify-in-go/SKILL.md#検証の順序と次へ進む条件)が要る。省けるのは、実装前に決まりの穴を見つける機会を失うと、業務を決める人が承知した場合だけである。工程 6 と 7 のテストが示すのは、コードが決まりどおりに動くことで、決まりに穴が無いことではない。

## 1. 決まりを一文で言う

**貸出が成立する時、その人の未返却の貸出は、その一件を含めて五冊以下である。**

| 場面 | 結果 |
|---|---|
| 四冊借りている人が借りる | 成立し、五冊になる |
| 五冊借りている人が借りる | 断る。理由は `ErrLoanLimit` |
| 四冊借りている人が、二台の端末で同時に借りる | 片方だけが成立する |

三つ目は、二つの貸出要求が同じ冊数を読んで個別に判定すると、片方だけが成立することを保証できない。工程 3 で排他制御の方法を選ぶ。

## 2. 型とドメインの判断

境界の両側を先に書く。未返却の貸出が六冊ある状態は、たとえば上限を下げる前の貸出記録が残っていると起こりうる。復元できて、次の貸出だけを断る。

```go
{id: "BDD-LENDING-002", name: "4冊借りている利用者は5冊目を借りられる", lent: four, wantDue: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC)},
{id: "BDD-LENDING-003", name: "5冊借りている利用者は6冊目を借りられない", lent: five, wantErr: domain.ErrLoanLimit},
{id: "a81f30", name: "上限を超えた記録がある利用者も借りられない", lent: six, wantErr: domain.ErrLoanLimit},
```

判定の無い `Borrow` で、003 と a81f30 が落ちる。

```text
--- FAIL: TestBorrowerBorrow/BDD-LENDING-003_5冊借りている利用者は6冊目を借りられない
    Error: Expected error with "貸出上限に達した" in chain but got nil.
```

冊数は受け取った値で判断し、DB を読まない。

```go
const loanLimit = 5

func (b Borrower) Borrow(id loanvo.LoanID, at loanvo.LentAt, calendar loanvo.LibraryCalendar) (BorrowResult, error) {
	if b.standing.Overdue() == loanvo.HasOverdue {
		return BorrowResult{}, ErrOverdueLoan
	}
	if b.standing.Lent().Value() >= loanLimit {
		return BorrowResult{}, ErrLoanLimit
	}
	// 成立した貸出と、貸した事実を返す。
}
```

## 3. DB の守りと保存

貸出上限に達したかは、貸出処理が更新しない既存の未返却の貸出行の件数で判定する。だから、利用者の行をロックしてから、別の SQL 文で数える。

```sql
-- name: LockUser :one
SELECT user_id FROM users WHERE user_id = $1 FOR UPDATE;

-- name: GetUserLoanStanding :one
SELECT count(*) AS active_count, count(o.loan_id) > 0 AS has_overdue
FROM active_loan a LEFT JOIN loan_overdue o USING (loan_id)
WHERE a.user_id = $1;
```

`FindBorrower` は、この二つを順に呼んで `Borrower` を返し、断らない。冊数を増やすどの経路も、先に `LockUser` を呼ぶ。

保存のテストは、書いた後の全行を読む。`ApplyLent` から `active_loan` への書き込みを抜くと、制約には当たらず、行の比較で落ちた。

```text
--- FAIL: TestLoanRepositoryApplyReturned/4b7d02_返すと貸出中の行が消え、返した事実が残る
    expected: []testsqlcgen.ActiveLoan{…}
    actual  : []testsqlcgen.ActiveLoan(nil)
```

## 4. usecase とトランザクション

読む、コマンドを一度呼ぶ、保存する、を一つの `Run` に置く。

```go
// borrowTxOptions は、業務制約「貸出上限」を守る。FindBorrower が利用者の行をロックしてから数えるので、
// 同じ利用者への貸出は一件ずつ進む。待った後に最新の件数を読むため、READ COMMITTED にする。
var borrowTxOptions = tx.Options{Isolation: tx.ReadCommitted}

receipt, err := u.tx.Run(ctx, borrowTxOptions, func(ctx context.Context) (LoanReceipt, error) {
	borrower, err := u.loans.FindBorrower(ctx, req.User, req.Book)
	if err != nil {
		return LoanReceipt{}, err
	}
	res, err := borrower.Borrow(loanID, req.LentAt, u.calendar)
	if err != nil {
		return LoanReceipt{}, err
	}
	if err := u.loans.ApplyLent(ctx, res.Event); err != nil {
		return LoanReceipt{}, err
	}
	return LoanReceipt{Loan: res.Event.LoanID(), Due: res.Event.Due()}, nil
})
```

`FindBorrower` を `Run` の外で呼ぶと、接続プールにフォールバックせず、トランザクションが無いというエラーを返した。

```text
Error: Received unexpected error:
       コンテキストにトランザクションが無い
```

この例の貸出は、冪等キーを受けない。応答が消えた時は、`errors.ConfirmBy` の文面で、借りている本の一覧を確かめてもらう。再送を受けるなら、キーも同じ `Run` に入れる。

## 5. 入口

handler は、変換して usecase を呼び、エラーをそのまま返す。テストは、本番と同じ `app.NewMux` を `httptest` に載せ、生成したクライアントで呼ぶ。

| 要求 | 確かめた応答 |
|---|---|
| 四冊借りている利用者 | 成立し、返却期限は 2026-10-15 |
| 五冊借りている利用者 | `FailedPrecondition`、理由コードは `loan_limit` |
| トークンが無い | `Unauthenticated` |

認可の interceptor を組み立てから外すと、主体を得られず、正しい要求も断られて落ちた。方針の表から一つの Procedure を消すと、登録の前の `CheckPolicies` が「手続きの方針が無い」を返した。

## 6. 二台から同時に借りる

四冊借りている利用者で、端末 A を読んだ直後に止め、端末 B を走らせる。B が A のロックを待ったことを、別の接続で見てから A を進める。

```go
a := integrationtest.Launch(ctx, s, func(ctx context.Context) (command.LoanReceipt, error) {
	return borrow(ctx, countingBorrow{pausedBorrow{repo, held}, pids[0]})
})
integrationtest.Receive(t, ctx, "端末Aの読み取り", held.Arrived)
b := integrationtest.Launch(ctx, s, func(ctx context.Context) (command.LoanReceipt, error) {
	return borrow(ctx, countingBorrow{repo, pids[1]})
})
integrationtest.WaitBlocked(t, ctx, observer, integrationtest.Receive(t, ctx, "端末Bの PID", pids[1]), integrationtest.Receive(t, ctx, "端末Aの PID", pids[0]), b)
close(held.Proceed)

require.NoError(t, integrationtest.Receive(t, ctx, "端末Aの応答", a).Err)
rejected := integrationtest.Receive(t, ctx, "端末Bの応答", b)
// 別の接続で、確定した貸出の冊数を active に読む。
require.Equal(t, 5, active, "確定した貸出の冊数")
require.ErrorIs(t, rejected.Err, domain.ErrLoanLimit)
```

`borrow` は、本番のコンストラクタで組んだ `BorrowBook` を呼ぶ。`countingBorrow` は接続の PID を知らせ、`pausedBorrow` は読んだ後に止める。SQL と判定は本物が行う。`-race -shuffle=on -count=30` でも通った。

## 7. 守りを外して赤を見る

一つずつ壊し、落ちたら戻した。

| 壊した所 | 落ちたテストと出力 |
|---|---|
| `>= loanLimit` を `> loanLimit` にする | `TestBorrowerBorrow` の BDD-LENDING-003 だけ。六冊の記録は、壊しても断られる |
| `FOR UPDATE` を外す | `TestBorrowBookKeepsLimitWhenConcurrent`。「ロックを待たずに完了」 |
| 数えてからロックする | 同じテスト。`expected: 5`、`actual: 6` |
| 読み取りと保存を、別々の `Run` にする | 同じテスト。`expected: 5`、`actual: 6` |
| 分離レベルを `RepeatableRead` に上げる | 同じテスト。`expected: 5`、`actual: 6` |

最後の行は、分離レベルを上げれば安全になるとは限らないことを示す。待った後も、待つ前のスナップショットで数えるからである。

この例が示すのは、二つの貸出が重なった時までである。同じロックを通らずに `active_loan` へ書く経路があれば、五冊は守れない。
