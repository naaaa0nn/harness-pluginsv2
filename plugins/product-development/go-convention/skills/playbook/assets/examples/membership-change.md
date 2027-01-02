# 例：貸出の上限を、会員の種類で変える

[一人10冊までの例](borrow-limit.md)が動いている所へ、新しい決まりが来た。見本の Go プロジェクトの複製を、実際に変えて動かした。

**貸出が成立する時、その利用者が借りている蔵書は、その一冊を含めて、一般会員は10冊以下、研究会員は20冊以下である。**

数が変わったのではなく、上限の決まり方が変わった。だから、定数を直さず、会員の種類を型にする。いまの利用者を全員、一般会員とみなすことは、業務を決める人が答える。

決まりが変わったので、形式検証もやり直す。この例は、型と移行の手順だけを示し、形式検証を載せていない。載せていないことは、省いてよいことを意味しない。省けるのは、[省ける条件](../../../verify-in-go/SKILL.md#検証の順序と次へ進む条件)を満たした時だけである。

## 新しい期待で、今のコードの赤を見る

19冊の研究会員は20冊目を借りられ、20冊なら断る。この二件を、型を変える前のテーブル駆動テストに追加する。見本の `NewBorrower` は種類を受け取らないので、期限の一覧と貸出停止だけを渡す。

```text
--- FAIL: TestBorrowerBorrow/BDD-LENDING-031_19冊借りている研究会員は20冊目を借りられる
    Error: Received unexpected error:
           借りられる冊数の上限に達した
```

落ちた理由は、ビルドの失敗ではなく、古い上限である。すでに20冊借りている研究会員の貸出を拒否するテストは、古い上限でも貸出が拒否されるので通る。定数を 20 にすれば二件とも通るが、一般会員の11冊目も通ってしまう。種類を区別しない今の型では、一般会員の上限10冊と研究会員の上限20冊を両方守れない。

## 型を変え、ビルドと検査に直す所を挙げさせる

`Membership` を封じた値（非公開フィールドだけを持つ構造体と、種類ごとのパッケージ変数）で表し、復元に使う `NewBorrower` の引数に足す。上限は種類だけで決まるので、`Membership` のメソッドにし、定数と `ErrLoanLimitUndefined` も、返却期限などと同じ `domain/vo` に置く。`Borrow` は `b.membership.LoanLimit()` を呼び、冊数と比べる。

```go
const (
	generalLoanLimit    = 10
	researcherLoanLimit = 20
)

// LoanLimit は、この種類の会員が同時に借りられる冊数を返す。
func (m Membership) LoanLimit() (int, error) {
	switch m {
	case MembershipGeneral:
		return generalLoanLimit, nil
	default:
		return 0, ErrLoanLimitUndefined
	}
}
```

研究会員をわざと書き忘れたまま、`go vet ./...` と `go tool closedtypes ./...` を走らせた。path は途中から示す。

```text
repository/marshaller/borrower.go:28:40: not enough arguments in call to borrower.NewBorrower
domain/borrower/borrower_test.go:35:50: not enough arguments in call to borrower.NewBorrower
domain/vo/membership.go:43:2: switchに、封じた値が足りない: MembershipResearcher
```

`go build ./...` は、出力の二行目にあるテストコードの引数不足を報告しない。`closedtypes` は、ビルドの通らない package を飛ばす。

テストで `NewBorrower` に種類を渡すと、今度は `LoanLimit` に研究会員の `case` がなくて、研究会員の二件とも落ちた。19冊のほうを示す。

```text
--- FAIL: TestBorrowerBorrow/BDD-LENDING-031_19冊借りている研究会員は20冊目を借りられる
    Error: Received unexpected error:
           会員の種類に貸出上限が無い
```

研究会員が、黙って10冊や無制限になることはない。研究会員の `case` を足すと、ドメインのテストも、`domain/borrower` への `closedtypes` も通った。`repository` は、次の節で種類を読めるようにして直す。

## SQL と保存値は、sqlc と実物の DB で見つける

会員の種類は、リソースである `member` の列にし、ロックする文で一緒に読む。[`LockMember`](../../../implement-in-go/assets/examples/db/query/borrower.sql) の `SELECT` に `membership` を足すだけで、ロックの強さ `FOR NO KEY UPDATE` は変えない。会員の種類を変更中のトランザクションがあれば、待った後に、変更後の種類を返す。

列を足す前に sqlc を走らせると、生成が止まった。

```text
db/query/borrower.sql:8:1: column "membership" does not exist
```

古いコードが会員の種類を指定せずに `member` に行を追加しても `membership` に `'general'` が入るよう、列を追加するときは `DEFAULT` を付ける。

```sql
ALTER TABLE member
  ADD COLUMN membership text NOT NULL DEFAULT 'general'
  CONSTRAINT member_membership_check CHECK (membership IN ('general', 'researcher'));
```

`marshaller` の `RowsToBorrower` は `ParseMembership` で値に戻し、失敗を `errors.Stored` に通す。通し忘れると、`closedtypes` が「errors.Stored に通していない」と挙げた。

ビルドと `closedtypes` が何も言わず、DB のテストだけが見つけたものもある。`DEFAULT` を付けずに列を足すと、`member` に行を足す所が落ちた。

```text
ERROR: null value in column "membership" of relation "member" violates not-null constraint (SQLSTATE 23502)
```

## 読む側から配り、最後に DEFAULT を外す

`member` を書くのは、貸出とは別の業務である。貸出処理での会員の種類の読み取りと、会員登録処理での書き込みは同時には切り替えられないので、移行を段階に分ける。

| 段 | すること | 戻せるか |
|---|---|---|
| 1 | 列を足す。古い Go のコードのまま、全テストが通った | 戻せる |
| 2 | 種類を読む新しいコードを、すべてのプロセスに配る | 戻せる |
| 3 | 会員の登録が `'researcher'` を書き始める | 古いコードも動くが、研究会員を10冊で断る |
| 4 | すべての書き手が種類を渡したら、`DEFAULT` を外す | 種類を渡さない古い書き手には戻せない |

段 2 が終わる前に段 3 へ進むと、同じ研究会員が、当たったプロセスしだいで10冊で断られる。

## 三つ目の種類で、名指しされない所を見る

`MembershipStaff` を足し、ほかを直さずに動かした。

| 所 | 何が言ったか |
|---|---|
| `Membership.LoanLimit` | `closedtypes` が「封じた値が足りない: MembershipStaff」と挙げた |
| `ParseMembership` | 何も言わない。文字列で分ける `switch` だからである |
| `member_membership_check` | 何も言わない。DB に保存する時に初めて拒まれる |
| ビルド、`go vet`、前からあるドメインのテスト | すべて通った |

だから、種類ごとに DB へ保存して読み戻すテストを置き、種類を足す時に一件足す。`ParseMembership` を直さないまま DB に `'staff'` が入ると、読み取りは `errors.ErrStoredValue` になった。先に読む側を配るのは、このためである。
