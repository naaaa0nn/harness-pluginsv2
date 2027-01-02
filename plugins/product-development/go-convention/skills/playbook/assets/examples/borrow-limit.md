# 例：一人10冊までを、型から競合のテストまで通す

[図書館の貸出](../../../implement-in-go/assets/examples/docs/lending/問題設定.md)の「一人が同時に借りられるのは10冊まで」を、工程 1 から 7 まで通す。工程ごとに、何を決め、どのテストが落ちるのを見たかを示す。コードは写さず、動く Go プロジェクトのファイルを指す。全体は[読み方](../../../implement-in-go/assets/examples/docs/実装の読み方.md)からたどれる。

Go 1.27.3 と PostgreSQL 18 のコンテナで動かした。落ちたテストは、見本の複製で実際に一つずつ壊して確かめたものである。

## 1. 決まりを一文で言う

**貸出が成立する時、その利用者が借りている蔵書は、その一冊を含めて10冊以下である。**

| 場面 | 結果 |
|---|---|
| 9冊借りている利用者が借りる | 成立し、10冊になる |
| 10冊借りている利用者が借りる | 断る。理由は `ErrLoanLimit` |
| 9冊借りている利用者が、二台の貸出機で同時に借りる | 片方だけが成立する |

三つ目は、二つの貸出要求が同じ冊数を読んで個別に判定すると、片方だけが成立することを保証できない。同時の操作で結果が変わる決まりなので、型を書く前に[形式検証](../../../implement-in-go/assets/examples/docs/lending/形式検証/貸出の形式検証.md)をする。[反例](../../../implement-in-go/assets/examples/docs/lending/形式検証/検証の記録.md#二台の貸出機が同時に操作する)から、上限を守る条件が二つ分かる。

- **利用者をロックしてから、借り手を読む。** 外すと、二台とも9冊と読んで順に貸し、11冊になる。工程 3 で守る。
- **時計は、記録を読んだ後に読む。** 外すと、待つ間に返却で空いた枠の貸出が、空く前の時刻で残り、その時刻には11冊借りていたことになる。工程 4 で守る。

## 2. 型とドメインの判断

冊数は一冊の蔵書だけでは分からないので、上限は蔵書 `Item` でなく借り手 `Borrower` が判断する。境界の両側を先に書く。11冊借りている記録は、たとえば上限を下げる前の貸出が残っていると起こりうる。復元できて、次の貸出だけを断る。

| ケース | 借りている冊数 | 期待 |
|---|---|---|
| BDD-LENDING-002 | 9 | `ItemBorrowedEvent` が返る |
| BDD-LENDING-003 | 10 | `ErrLoanLimit` |
| `a81f30` | 11 | `ErrLoanLimit` |

上限の判定が無い [`Borrow`](../../../implement-in-go/assets/examples/internal/contexts/lending/domain/borrower/borrower.go) では、BDD-LENDING-003 と `a81f30` が落ちる。拒否の順を見る PBT の `a81f31` も落ちる。

```text
--- FAIL: TestBorrowerBorrow/BDD-LENDING-003_10冊借りている利用者は、11冊目を借りられない
    Error: Expected error with "借りられる冊数の上限に達した" in chain but got nil.
```

冊数は、復元の時に受け取った貸出中の返却期限の数で数え、DB を読まない。延滞と貸出停止は、上限より先に断る。

`Borrow` が返す `ItemBorrowedEvent` を、蔵書の `Lend` が引数に取る。借り手の答えを渡し忘れた貸出は、コンパイルを通らない。ゼロ値と、別の蔵書のイベントは、`Lend` が断る。保存するのは、`Lend` が返す `ItemLentEvent` だけである。

## 3. DB の守りと保存

冊数は、この貸出が書き換えない、ほかの貸出の行で決まる。[守る仕組みを選ぶ順](../../../../internal/concurrency-control/SKILL.md)に当てると、親の行の悲観ロックになる。親の行は、利用者の `member` の行である。

[`BorrowerRepository.FindByID`](../../../implement-in-go/assets/examples/internal/contexts/lending/repository/borrower_repository.go) が、[二つの SQL 文](../../../implement-in-go/assets/examples/db/query/borrower.sql)を順に送る。

1. `LockMember` が、利用者の行を `FOR NO KEY UPDATE` でロックする。
2. `ListOnLoanAndSuspension` が、貸出中の返却期限と、最も遅い貸出停止の最後の日を、一つの文で読む。

`FOR UPDATE` にしない理由と、期限と貸出停止を一つの文で読む理由は、[永続化の「操作の競合」](../../../implement-in-go/assets/examples/docs/lending/永続化.md#操作の競合)にある。`FindByID` は、借りられるかを判断しない。冊数を増やすどの経路も、先に `LockMember` を呼ぶ。

保存のテストは、書いた後の全行を読む。`ApplyLent` から `item_lent` への書き込みを抜くと、DB の制約には当たらず、`TestItemRepositoryApply` の `4b7d01` が行の比較で落ちた。

## 4. usecase とトランザクション

借り手を読む、蔵書を読む、時計を読む、二つの集約に判断させる、保存する、の順で、[一つの `Run`](../../../implement-in-go/assets/examples/internal/contexts/lending/usecase/orchestration/borrow_item.go) に置く。並びの理由は[実装の読み方](../../../implement-in-go/assets/examples/docs/実装の読み方.md#なぜ-orchestration-を集約の外に置くか)にある。分離レベルは `READ COMMITTED` を名指しし、ロックを待った後に最新の貸出を読む。

`borrowers.FindByID` を `Run` の外で呼ぶと、接続プールで代わりに読むことはせず、エラーを返した。

```text
Error: Received unexpected error:
       コンテキストにトランザクションが無い
```

この例の貸出は、冪等キーを受けない。応答が消えた時は、`errors.ConfirmBy` の文面で、借りている蔵書の一覧を確かめてもらう。一覧に無ければ、もう一度借りてもらってよい。

先の貸出が後から成立していても、同じ蔵書の二度目は断り、二重には貸さない。断る理由は「貸出中」とは限らず、10冊目だったなら「上限」になる。だから、断られたら、理由によらず一覧をもう一度見てもらう。再送を受けるなら、キーも同じ `Run` に入れる。

## 5. 入口

handler は、変換して usecase を呼び、エラーをそのまま返す。[テスト](../../../implement-in-go/assets/examples/api/internal/handler/lending/lending_test.go)は、本番と同じ `app.NewMux` を `httptest` に載せ、生成したクライアントで呼ぶ。

| 要求 | 確かめた応答 |
|---|---|
| 空きの蔵書を借りる | 成立する。続けて `ListMyItems` を呼ぶと、その蔵書が期限 2026-10-15 で載る |
| 貸出中の蔵書を借りる | `FailedPrecondition`、理由コードは `item_on_loan` |
| トークンが無い | `Unauthenticated` |

上限の拒否も同じ変換を通るので、入口では繰り返さない。

認証の interceptor を組み立てから外すと、主体を得られず、正しい要求も断られて落ちた。方針の表から一つの Procedure を消すと、登録の前に呼ぶ `CheckPolicies` のテスト `c0a4d1` が「手続きの方針が無い」で落ちた。

## 6. 二台から同時に借りる

[借り手の競合のテスト](../../../implement-in-go/assets/examples/internal/contexts/lending/usecase/orchestration/borrow_concurrency_test.go)で、本番のコンストラクタで組んだ `BorrowItemUsecase` を二つ同時に動かす。[SQL を送る直前で止める部品](../../../verify-in-go/SKILL.md#どのテストでも守ること) `interleave` は DB ドライバに差し込むので、リポジトリも SQL も判定も本物である。

- **狙った一つの順**（BDD-LENDING-011）：9冊借りている利用者で、先の操作を借り手を読んだ直後に止める。後の操作が先の操作のロックを待ったことを見てから、先の操作を進める。先は成立し、後は `ErrLoanLimit` で断られる。別の接続で読んだ冊数は10である。
- **順の総当たり**（`b6e2e1`）：止める所を人が決めず、割り込みの順を変えて同じ結果を確かめる。

## 7. 守りを外すとテストが落ちるのを見る

判定、ロック、読む順、`Run` の範囲、分離レベル、時計の位置を一つずつ壊し、落ちたら戻した。壊した所と落ちたテストは、見本の[テストの資料](../../../implement-in-go/assets/examples/docs/テスト.md#道具が作れない誤り)にまとめてある。そこから、次の二つが分かる。

- **狙った一つの順だけでは、見逃す誤りがある。** 保存だけを別の `Run` に分けると、BDD-LENDING-011 は通り、総当たりの `b6e2e1` は落ちた。BDD-LENDING-011 では、先の操作が保存まで終えてから、後の操作が進むからである。
- **分離レベルを上げれば安全になるとは限らない。** `REPEATABLE READ` にすると、借り手を読んでからロックする時と同じテストが落ちた。ロックを待った後も、待つ前のスナップショットの記録を読むからである。

この例が示すのは、二つの貸出が重なった時までである。同じロックを通らずに `loan` へ書く経路があれば、10冊は守れない。
