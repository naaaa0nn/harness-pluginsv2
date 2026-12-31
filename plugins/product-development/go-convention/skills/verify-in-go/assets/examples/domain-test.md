# 例：貸出の判断を、ドメインのテストで網羅する

テストを書く前にこの例を読み、ケース表のフィールド順、ループ内で一度だけ行う実行と検証、`require` と `assert` の使い分けを確認する。テスト関数と型の名前、BDD の ID、値は対象の資料から取る。

この例は、上限が5冊で貸出停止の無い、別の図書館を題材にする。[実装の見本](../../../implement-in-go/assets/examples/docs/lending/問題設定.md)とは決まりが違う。

資料 `docs/lending/業務知識.md` の BDD のうち、このテストが主に担う四つ（BDD-LENDING-001、BDD-LENDING-002、BDD-LENDING-003、BDD-LENDING-004）を、ID、見出し、gherkin をそのまま転記している。業務知識の資料に無い追加ケース（`7c2e19`）では、BDD-LENDING-002 と BDD-LENDING-003 が検証する貸出上限の決まりを別の冊数で確かめ、生成したケース ID を使う。延滞があり、貸出上限にも達しているときに `Borrow` が返すエラーは資料から決まらないため、エラーの優先順位は未決とし、テストを書く人が貸出の決まりを決めた人に判断を求める。

テスト対象の公開 API を示す。

```text
func NewCount(n int) (Count, error)                  // 負なら ErrCountNegative
func NewStanding(lent, overdue Count) Standing
func NewLentAt(at time.Time) LentAt
func NewBorrower(standing Standing) Borrower
func (b Borrower) Borrow(lentAt LentAt) (OnLoan, error) // ErrUserHasOverdue、ErrLoanLimitReached
func (l OnLoan) Due() Due
func (d Due) Day() time.Time
```

`lending_test.go`:

```go
package lending_test

// BDD の資料: docs/lending/業務知識.md

import (
	"testing"
	"time"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/go-test-convention/examples/lending"
)

func TestBorrowerBorrow(t *testing.T) {
	t.Parallel()

	// 表で使う冊数。生成の条件は Count のテストが確かめるので、ここで失敗するなら表以前の問題である。
	none, err := lending.NewCount(0)
	require.NoError(t, err)
	one, err := lending.NewCount(1)
	require.NoError(t, err)
	two, err := lending.NewCount(2)
	require.NoError(t, err)
	four, err := lending.NewCount(4)
	require.NoError(t, err)
	five, err := lending.NewCount(5)
	require.NoError(t, err)

	tests := []struct {
		id          string
		name        string
		description string
		lent        lending.Count  // Given: 借りている冊数
		overdue     lending.Count  // Given: 延滞の貸出の冊数
		lentAt      lending.LentAt // When:  貸出の時点
		wantDueDay  time.Time      // Then:  返却期限の日（取り出した値）
		wantErr     error          // Then:  nil なら借りられる
	}{
		{
			id:   "BDD-LENDING-001",
			name: "延滞の無い利用者が本を借りると貸出中の貸出が生まれる",
			description: `Given: 利用者Aは本を1冊も借りていない
  And: 利用者Aの延滞の貸出は無い
When: 利用者Aが2026年10月1日 10:00に本を借りる
Then: 貸出中の貸出が生まれる
  And: 返却期限は2026年10月15日である`,
			lent:       none,
			overdue:    none,
			lentAt:     lending.NewLentAt(time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)),
			wantDueDay: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC),
		},
		{
			id:   "BDD-LENDING-002",
			name: "4冊借りている利用者は5冊目を借りられる",
			description: `Given: 利用者Aは貸出中の本を4冊借りている
  And: 利用者Aの延滞の貸出は無い
When: 利用者Aが2026年10月1日 10:00に本を借りる
Then: 貸出中の貸出が生まれる
  And: 返却期限は2026年10月15日である`,
			lent:       four,
			overdue:    none,
			lentAt:     lending.NewLentAt(time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)),
			wantDueDay: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC),
		},
		{
			id:   "BDD-LENDING-003",
			name: "5冊借りている利用者は6冊目を借りられない",
			description: `Given: 利用者Aは貸出中の本を5冊借りている
  And: 利用者Aの延滞の貸出は無い
When: 利用者Aが2026年10月1日 10:00に本を借りる
Then: 貸出は生まれない
  Reason: 借りられる上限は5冊で、利用者Aの5冊は上限に達している`,
			lent:    five,
			overdue: none,
			lentAt:  lending.NewLentAt(time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)),
			wantErr: lending.ErrLoanLimitReached,
		},
		{
			id:   "BDD-LENDING-004",
			name: "延滞の貸出がある利用者は本を借りられない",
			description: `Given: 利用者Bは延滞の貸出を1冊持っている
  And: 利用者Bの借りている冊数は1冊である
When: 利用者Bが2026年10月20日 10:00に本を借りる
Then: 貸出は生まれない`,
			lent:    one,
			overdue: one,
			lentAt:  lending.NewLentAt(time.Date(2026, 10, 20, 10, 0, 0, 0, time.UTC)),
			wantErr: lending.ErrUserHasOverdue,
		},
		{
			id:   "7c2e19",
			name: "2冊借りている利用者は3冊目を借りられる",
			description: `Given: 利用者は貸出中の本を2冊借りている
  And: 利用者の延滞の貸出は無い
When: 利用者が2026年10月1日 10:00に本を借りる
Then: 貸出中の貸出が生まれる
  And: 返却期限は2026年10月15日である`,
			lent:       two,
			overdue:    none,
			lentAt:     lending.NewLentAt(time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)),
			wantDueDay: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC),
		},
	}

	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()

			borrower := lending.NewBorrower(lending.NewStanding(tt.lent, tt.overdue))

			got, err := borrower.Borrow(tt.lentAt)
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Zero(t, got)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, tt.wantDueDay, got.Due().Day())
		})
	}
}
```

## 読み方

表の前では、表で使う値オブジェクトを `New*` と `require.NoError` で作る。Given のフィールドは値オブジェクトの型で持つ。表を縦に読むと、資料の `Given:` に対応する `lent`（借りている冊数）と `overdue`（延滞の冊数）に加え、貸出の時点と期待値の差分も分かる。

各ケースの実行と検証は、一つのループ本体で共用する。拒むケースは `require.ErrorIs` の後に `assert.Zero` で結果がゼロ値であることを見る。受けるケースは、取り出した返却期限の日を比べる。
