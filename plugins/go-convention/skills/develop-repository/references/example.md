# 例：図書館の貸出の永続化

図書館の貸出を保存する `LoanRepository` とテストを示す。テーブルと制約は対象の資料から取る。`loanvo` は貸出の `domain/vo` の別名である。

## テーブル

出来事の `loan` と `loan_return` は追記だけにし、貸出中であることは `active_loan` の行で表す。

```sql
CREATE TABLE loan (                  -- 貸した事実
  loan_id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users,
  book_id uuid NOT NULL,
  lent_at timestamptz NOT NULL,
  due_on  date NOT NULL,
  UNIQUE (loan_id, book_id, user_id)
);
CREATE TABLE loan_overdue (          -- 延滞になった事実
  loan_id    uuid PRIMARY KEY REFERENCES loan,
  overdue_at timestamptz NOT NULL
);
CREATE TABLE loan_return (           -- 返した事実
  loan_id     uuid PRIMARY KEY REFERENCES loan,
  returned_at timestamptz NOT NULL
);
CREATE TABLE active_loan (           -- いま貸出中であること。返却で消す
  loan_id uuid PRIMARY KEY,
  book_id uuid NOT NULL CONSTRAINT active_loan_book_id_key UNIQUE, -- 一冊に貸出中は一件
  user_id uuid NOT NULL,
  version bigint NOT NULL,           -- 状態が変わるたびに一つ進む
  FOREIGN KEY (loan_id, book_id, user_id) REFERENCES loan (loan_id, book_id, user_id)
);
```

```sql
-- name: LockUser :one
SELECT user_id FROM users WHERE user_id = $1 FOR UPDATE;

-- name: GetUserLoanStanding :one
SELECT count(*) AS active_count, count(o.loan_id) > 0 AS has_overdue
FROM active_loan a LEFT JOIN loan_overdue o USING (loan_id)
WHERE a.user_id = $1;

-- name: GetLoan :one
SELECT l.loan_id, l.due_on,
  (a.loan_id IS NOT NULL)::boolean AS is_active,
  (o.loan_id IS NOT NULL)::boolean AS is_overdue,
  (r.loan_id IS NOT NULL)::boolean AS is_returned,
  COALESCE(a.version, 0)::bigint AS version -- is_active の時だけ使う
FROM loan l
LEFT JOIN active_loan a USING (loan_id)
LEFT JOIN loan_overdue o USING (loan_id)
LEFT JOIN loan_return r USING (loan_id)
WHERE l.loan_id = $1;

-- name: DeleteActiveLoan :execrows
DELETE FROM active_loan WHERE loan_id = @loan_id AND version = @read_version;
```

`INSERT` の query は省く。利用者の冊数を増やす書き込みは、どれも先に `LockUser` を呼ぶ。同じ本を二人が同時に借りると、後の一方の `InsertActiveLoan` が `active_loan_book_id_key` の違反になり、翻訳で「貸出中の本を借りる」になる。

## 翻訳の対応と Find

```go
// ErrLoanVersionConflict は、読んだ後に、別の操作が貸出の状態を変えたことを表す。
var ErrLoanVersionConflict = errors.Define(errors.ErrConflict, "貸出が先に更新された")

// loanConstraints は、永続化の制約の名前から、永続化が決めた業務の結果の具体エラーへの対応である。
var loanConstraints = rdb.Constraints{
	"active_loan_book_id_key": domain.ErrBookOnLoan,
}

func (r *LoanRepository) queries(ctx context.Context) (*sqlcgen.Queries, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return nil, err
	}
	return sqlcgen.New(executor), nil
}

// FindBorrower は、利用者の行をロックしてから貸出状況を数え、本を借りようとしている利用者を返す。借りられるかは判断しない。
func (r *LoanRepository) FindBorrower(ctx context.Context, user vo.UserID, book vo.BookID) (domain.Borrower, error) {
	q, err := r.queries(ctx)
	if err != nil {
		return domain.Borrower{}, err
	}
	// ロックと集計を一つの SQL 文にすると、待った後も、待つ前の冊数が返る。
	if _, err := q.LockUser(ctx, rdb.UUIDColumn(user.Value())); err != nil {
		return domain.Borrower{}, rdb.Translate(ctx, err, nil)
	}
	row, err := q.GetUserLoanStanding(ctx, rdb.UUIDColumn(user.Value()))
	if err != nil {
		return domain.Borrower{}, rdb.Translate(ctx, err, nil)
	}
	return marshaller.GetUserLoanStandingRowToBorrower(user, book, row)
}

// FindLoan は、貸出を、いまの状態の型で返す。
func (r *LoanRepository) FindLoan(ctx context.Context, id loanvo.LoanID) (domain.Loan, error) {
	q, err := r.queries(ctx)
	if err != nil {
		return nil, err
	}
	row, err := q.GetLoan(ctx, rdb.UUIDColumn(id.Value()))
	if err != nil {
		return nil, rdb.Translate(ctx, err, nil)
	}
	return marshaller.GetLoanRowToLoan(id, row)
}
```

## marshaller と Apply

```go
package marshaller

// ErrStoredLoanCorrupted は、保存された貸出を値オブジェクトへ戻せないことを表す。運用者がデータを直すまで解決しない。
var ErrStoredLoanCorrupted = errors.Define(errors.ErrInternal, "保存された貸出を復元できない")

var ErrStoredLentCount = errors.Define(ErrStoredLoanCorrupted, "保存された貸出冊数が不正")

func GetUserLoanStandingRowToBorrower(user vo.UserID, book vo.BookID, row sqlcgen.GetUserLoanStandingRow) (domain.Borrower, error) {
	lent, err := loanvo.NewLentCount(int(row.ActiveCount))
	if err != nil {
		return domain.Borrower{}, ErrStoredLentCount.WithDetails(errors.Details{
			TargetKey: "user_id", TargetID: user.String(), FailedStep: "restore_lent_count",
		})
	}
	overdue := loanvo.NoOverdue
	if row.HasOverdue {
		overdue = loanvo.HasOverdue
	}
	return domain.NewBorrower(user, book, loanvo.NewStanding(lent, overdue)), nil
}

// GetLoanRowToLoan は、どのテーブルに行があるかで状態の型を選ぶ。両立しない組は、書き忘れか破損である。
func GetLoanRowToLoan(id loanvo.LoanID, row sqlcgen.GetLoanRow) (domain.Loan, error) {
	switch {
	case row.IsActive && !row.IsReturned && row.IsOverdue:
		return domain.RestoreOverdue(id, loanvo.NewVersion(row.Version))
	case row.IsActive && !row.IsReturned:
		return domain.RestoreOnLoan(id, loanvo.NewDue(row.DueOn), loanvo.NewVersion(row.Version))
	case !row.IsActive && row.IsReturned:
		return domain.RestoreReturned(id)
	default:
		return nil, ErrStoredLoanCorrupted.WithDetails(errors.Details{
			TargetKey: "loan_id", TargetID: id.String(), FailedStep: "restore_loan",
		})
	}
}

// ReturnedToDeleteActiveLoanParams は、読んだ version（イベントの version の一つ前）を削除の条件にする。
func ReturnedToDeleteActiveLoanParams(evt domain.Returned) sqlcgen.DeleteActiveLoanParams {
	return sqlcgen.DeleteActiveLoanParams{
		LoanID:      rdb.UUIDColumn(evt.LoanID().Value()),
		ReadVersion: evt.Version().Value() - 1,
	}
}

func ReturnedToInsertLoanReturnParams(evt domain.Returned, returnedAt time.Time) sqlcgen.InsertLoanReturnParams {
	return sqlcgen.InsertLoanReturnParams{
		LoanID:     rdb.UUIDColumn(evt.LoanID().Value()),
		ReturnedAt: returnedAt,
	}
}
```

```go
// ApplyLent は、貸した事実と、貸出中であることを記録する。時点はイベントが持つので、時計を読まない。
func (r *LoanRepository) ApplyLent(ctx context.Context, evt domain.Lent) error {
	q, err := r.queries(ctx)
	if err != nil {
		return err
	}
	if err := q.InsertLoan(ctx, marshaller.LentToInsertLoanParams(evt)); err != nil {
		return rdb.Translate(ctx, err, loanConstraints)
	}
	if err := q.InsertActiveLoan(ctx, marshaller.LentToInsertActiveLoanParams(evt)); err != nil {
		return rdb.Translate(ctx, err, loanConstraints)
	}
	return nil
}

// ApplyReturned は、貸出中の行を消し、返した事実を記録する。
func (r *LoanRepository) ApplyReturned(ctx context.Context, evt domain.Returned) error {
	q, err := r.queries(ctx)
	if err != nil {
		return err
	}
	deleted, err := q.DeleteActiveLoan(ctx, marshaller.ReturnedToDeleteActiveLoanParams(evt))
	if err != nil {
		return rdb.Translate(ctx, err, loanConstraints)
	}
	if deleted == 0 { // 先に別の操作が状態を変えた
		return ErrLoanVersionConflict
	}
	// 返却は時刻で何も判断しないので、時点はここで時計から一度だけ取る。
	if err := q.InsertLoanReturn(ctx, marshaller.ReturnedToInsertLoanReturnParams(evt, r.clock.Now())); err != nil {
		return rdb.Translate(ctx, err, loanConstraints)
	}
	return nil
}
```

`ApplyOverdue` は、`loan_overdue` の行、進めた `version`、延滞の通知のリクエストを一緒に書き、時点を同じ値にする。

## テスト：貸した後と返した後の行を読む

```sql
-- db/query/loan_test_support.sql。本番と別の生成の package（testsqlcgen）へ生成する。
-- name: ListLoansForTest :many
SELECT * FROM loan ORDER BY loan_id;

-- active_loan と loan_return も同じ形にする。
```

`active_loan` を書き忘れても、制約には当たらない。貸した後にも行を読んで見つける。

```go
func TestLoanRepositoryApplyReturned(t *testing.T) {
	loanID := loanvo.NewLoanIDFromUUID(uuid.MustParse(loanA))
	userID := vo.NewUserIDFromUUID(uuid.MustParse(userA))
	bookID := vo.NewBookIDFromUUID(uuid.MustParse(bookA))
	rowLoan, rowUser, rowBook := rdb.UUIDColumn(loanID.Value()), rdb.UUIDColumn(userID.Value()), rdb.UUIDColumn(bookID.Value())
	lentAt := time.Date(2026, 10, 1, 10, 0, 0, 0, time.UTC)
	returnedAt := time.Date(2026, 10, 8, 10, 0, 0, 0, time.UTC)
	loan := testsqlcgen.Loan{LoanID: rowLoan, UserID: rowUser, BookID: rowBook, LentAt: lentAt, DueOn: time.Date(2026, 10, 15, 0, 0, 0, 0, time.UTC)}
	repo := repository.NewLoanRepository(fixedClock{now: returnedAt})
	txm := tx.NewPostgresManager(suite.Database.Client(), slog.New(slog.DiscardHandler))

	tests := []struct {
		id, name, description string
		wantLoans             []testsqlcgen.Loan       // 貸した後も、返した後も同じ
		wantActiveAfterLent   []testsqlcgen.ActiveLoan // 返した後は空
		wantReturns           []testsqlcgen.LoanReturn // 貸した後は空
	}{
		{
			id:   "4b7d02",
			name: "返すと貸出中の行が消え、返した事実が残る",
			description: `Given: 利用者Aが本Aを借りている
When: 本を返す
Then: 貸した事実と返した事実が残り、貸出中ではなくなる`,
			wantLoans:           []testsqlcgen.Loan{loan},
			wantActiveAfterLent: []testsqlcgen.ActiveLoan{{LoanID: rowLoan, BookID: rowBook, UserID: rowUser, Version: 1}},
			wantReturns:         []testsqlcgen.LoanReturn{{LoanID: rowLoan, ReturnedAt: returnedAt}},
		},
	}
	for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			suite.Run(t) // 全テーブルを空にする
			ctx := t.Context()
			builders.NewLoanBuilder().WithID(loanID).WithUser(userID).WithBook(bookID).WithLentAt(lentAt).Build(ctx, t) // 本番の Borrow と ApplyLent を通す
			rows := testsqlcgen.New(suite.Reader)
			assertRows := func(wantActive []testsqlcgen.ActiveLoan, wantReturns []testsqlcgen.LoanReturn) {
				t.Helper()
				loans, err := rows.ListLoansForTest(ctx)
				require.NoError(t, err)
				active, err := rows.ListActiveLoansForTest(ctx)
				require.NoError(t, err)
				returns, err := rows.ListLoanReturnsForTest(ctx)
				require.NoError(t, err)
				assert.Equal(t, tt.wantLoans, loans)
				assert.Equal(t, wantActive, active)
				assert.Equal(t, wantReturns, returns)
			}
			assertRows(tt.wantActiveAfterLent, nil)
			others := dbassert.RowDigestsExcept(t, suite.Reader, "loan", "active_loan", "loan_return")

			_, err := txm.Run(ctx, tx.Options{Isolation: tx.ReadCommitted, RetryOn: tx.NoRetry, MaxRetries: 0}, func(ctx context.Context) (struct{}, error) {
				loan, err := repo.FindLoan(ctx, loanID)
				if err != nil {
					return struct{}{}, err
				}
				res, err := loan.Return()
				if err != nil {
					return struct{}{}, err
				}
				return struct{}{}, repo.ApplyReturned(ctx, res.Event)
			})

			require.NoError(t, err)
			assertRows(nil, tt.wantReturns)
			assert.Equal(t, others, dbassert.RowDigestsExcept(t, suite.Reader, "loan", "active_loan", "loan_return"))
		})
	}
}
```

`loanA`、`userA`、`bookA` は、固定の UUID を持つファイルスコープの `const` である。`suite.Reader` は時刻の列を UTC で読むように組んであるので、期待の時刻も UTC で書けば行の型のまま比べられる。

同じ本を二人が同時に借りる BDD は、二つのトランザクションでそれぞれ `FindBorrower` まで進め、一つ目の `ApplyLent` を確定させた後に二つ目の `ApplyLent` を呼び、`domain.ErrBookOnLoan` と、`loan` と `active_loan` がどちらも一行だけであることを確かめる。

`RowDigestsExcept` は対象外のテーブルを除き、行全体を安定した順序で直列化してテーブルごとのハッシュを返す。同じ行が複数ある場合も件数分を含める。
