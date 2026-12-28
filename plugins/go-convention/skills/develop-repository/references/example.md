# 例：図書館の貸出の永続化

イミュータブルデータモデルで図書館の貸出を保存する場合の `LoanRepository` とテストを示す。テーブルと制約は対象の資料から取る。`loanvo` は貸出の `domain/vo` の別名である。リソース中心の資料にイベント履歴のテーブルや version を足す根拠にはしない。

## 翻訳の対応と Find

```go
// ErrStoredLoanCorrupted は、保存された貸出を値オブジェクトへ戻せないことを表す。運用者がデータを直すまで解決しない。
var ErrStoredLoanCorrupted = errors.Define(errors.ErrInternal, "保存された貸出を復元できない")

// ErrLoanVersionConflict は、同じ貸出の同じ version が先に記録されたことを表す。
var ErrLoanVersionConflict = errors.Define(errors.ErrConflict, "貸出が先に更新された")

// loanConstraints は、永続化の制約の名前から、永続化が決めた業務の結果の具体エラーへの対応である。
var loanConstraints = rdb.Constraints{
	"loans_book_active_key":             domain.ErrBookOnLoan,
	"loan_base_events_loan_version_key": ErrLoanVersionConflict,
}

var ErrStoredLentCount = errors.Define(ErrStoredLoanCorrupted, "保存された貸出冊数が不正")

func (r *LoanRepository) queries(ctx context.Context) (*sqlcgen.Queries, error) {
	executor, err := rdb.ExecutorFromContext(ctx)
	if err != nil {
		return nil, err
	}
	return sqlcgen.New(executor), nil
}

// FindBorrower は、利用者の行をロックしてから貸出状況を数え、本を借りようとしている利用者を返す。借りられるかは判断しない。
func (r *LoanRepository) FindBorrower(ctx context.Context, user vo.UserNo, book vo.BookNo) (domain.Borrower, error) {
	q, err := r.queries(ctx)
	if err != nil {
		return domain.Borrower{}, err
	}
	// ロックと集計を一つの SQL 文にすると、待った後も、待つ前の冊数が返る。
	if _, err := q.LockUser(ctx, user.Value()); err != nil {
		return domain.Borrower{}, rdb.Translate(ctx, err, nil)
	}
	row, err := q.GetUserLoanStanding(ctx, user.Value())
	if err != nil {
		return domain.Borrower{}, rdb.Translate(ctx, err, nil)
	}
	lent, err := loanvo.NewLentCount(int(row.ActiveCount))
	if err != nil {
		return domain.Borrower{}, ErrStoredLentCount.WithDetails(errors.Details{
			TargetKey: "user_id", TargetID: user.Value(), FailedStep: "restore_lent_count",
		})
	}
	overdue := loanvo.NoOverdue
	if row.HasOverdue {
		overdue = loanvo.HasOverdue
	}
	return domain.NewBorrower(user, book, loanvo.NewStanding(lent, overdue)), nil
}
```

```sql
-- name: LockUser :one
SELECT user_no FROM users WHERE user_no = $1 FOR UPDATE;
```

利用者の冊数を増やす書き込みは、どれも先に `LockUser` を呼ぶ。同じ本を二人が同時に借りると、後の一方の `InsertLoan` が部分一意インデックス `loans_book_active_key` の違反になり、翻訳で「貸出中の本を借りる」になる。

## marshaller と Apply

```go
package marshaller

// eventTypeReturned は、基底イベントの種類の列に書く返却の値である。
const eventTypeReturned = "returned"

// Stamps は、一回の保存で共有する出来事の時点と識別子である。
type Stamps struct {
	OccurredAt time.Time
	EventID    pgtype.UUID
}

func ReturnedToInsertLoanBaseEventParams(evt domain.Returned, st Stamps) sqlcgen.InsertLoanBaseEventParams {
	return sqlcgen.InsertLoanBaseEventParams{
		EventID:    st.EventID,
		LoanID:     rdb.UUIDColumn(evt.LoanID().Value()),
		EventType:  eventTypeReturned,
		Version:    evt.Version().Value(),
		OccurredAt: st.OccurredAt,
	}
}

// ReturnedToUpdateLoanStateParams は、読んだ version（イベントの version の一つ前）を条件に、状態と version を進める引数を作る。
func ReturnedToUpdateLoanStateParams(evt domain.Returned) sqlcgen.UpdateLoanStateParams {
	return sqlcgen.UpdateLoanStateParams{
		LoanID:         rdb.UUIDColumn(evt.LoanID().Value()),
		Status:         loanvo.StatusReturned.Value(),
		CurrentVersion: evt.Version().Value(),
		ReadVersion:    evt.Version().Value() - 1,
	}
}
```

```go
// ApplyReturned は、返却の出来事を記録し、貸出の状態を返却済みにする。
// 返却は時刻で何も判断しないので、出来事の時点を時計から一度だけ取る。
func (r *LoanRepository) ApplyReturned(ctx context.Context, evt domain.Returned) error {
	q, err := r.queries(ctx)
	if err != nil {
		return err
	}
	// この時点と ID は、取り消される記録に閉じ、確定前に外へ出ない。
	st := marshaller.Stamps{OccurredAt: r.clock.Now(), EventID: rdb.UUIDColumn(r.ids.NewID())}
	if err := q.InsertLoanBaseEvent(ctx, marshaller.ReturnedToInsertLoanBaseEventParams(evt, st)); err != nil {
		return rdb.Translate(ctx, err, loanConstraints)
	}
	if err := q.InsertLoanReturnedEvent(ctx, st.EventID); err != nil {
		return rdb.Translate(ctx, err, loanConstraints)
	}
	updated, err := q.UpdateLoanState(ctx, marshaller.ReturnedToUpdateLoanStateParams(evt))
	if err != nil {
		return rdb.Translate(ctx, err, loanConstraints)
	}
	if updated == 0 { // 先に別の操作が version を進めた
		return ErrLoanVersionConflict
	}
	return nil
}
```

`ApplyLent` は、返却期限を決めるのに使った貸出の時点（イベントが持つ）を `Stamps` の `OccurredAt` にし、時計を読まない。`ApplyOverdue` は、延滞の出来事と同じ `Stamps` から延滞の通知のリクエストの引数も作り、リクエストの時点を延滞の出来事の時点と同じ値にする。

## テスト専用の読み取りと突き合わせ

```sql
-- db/query/lending_loan_test_support.sql。本番と別の生成の package（testsqlcgen）へ生成する。
-- name: ListLoansForTest :many
SELECT * FROM loans ORDER BY loan_id;

-- name: ListLoanBaseEventsForTest :many
SELECT * FROM loan_base_events ORDER BY event_id;

-- name: ListLoanReturnedEventsForTest :many
SELECT * FROM loan_returned_events ORDER BY event_id;
```

資料の After の表は、生成された行の型でケースに写す。資料の識別子は、表の前で一度だけ変換しておく。

```go
// 資料の L-001。固定の UUID の文字列を、表の前で値オブジェクトと行の型へ一度ずつ変換する。
loanID := loanvo.NewLoanIDFromUUID(uuid.MustParse(loanL001))
rowL001 := rdb.UUIDColumn(loanID.Value())
```

```go
wantLoans: []testsqlcgen.Loan{
	{LoanID: rowL001, UserNo: "U-001", BookNo: "B-001", Status: "returned", DueOn: dueOn, CurrentVersion: 2},
},
wantBaseEvents: []testsqlcgen.LoanBaseEvent{
	{EventID: rowLentEvent, LoanID: rowL001, EventType: "lent", Version: 1, OccurredAt: lentAt},
	{EventID: rowReturnedEvent, LoanID: rowL001, EventType: "returned", Version: 2, OccurredAt: returnedAt},
},
wantReturnedEvents: []pgtype.UUID{rowReturnedEvent}, // 列が一つのテーブルは、その列の型の一覧になる
```

```go
for _, tt := range tests { // 同じ実 DB を全ケースが共有するため直列で走らせる。
	t.Run(tt.id+" "+tt.name, func(t *testing.T) {
		suite.Run(t) // 全テーブルを空にする
		ctx := t.Context()
		tt.before(ctx, t) // 持ち主の書き込み経路で Before を作る Builder
		excluded := []string{"loans", "loan_base_events", "loan_returned_events"}
		before := dbassert.RowDigestsExcept(t, suite.Reader, excluded...)

		err := txm.Run(ctx, tx.Options{Isolation: tx.ReadCommitted, RetryOn: tx.NoRetry, MaxRetries: 0}, func(ctx context.Context) error { // 本番と同じトランザクションの管理
			loan, err := repo.FindLoan(ctx, loanID)
			if err != nil {
				return err
			}
			res, err := loan.Return()
			if err != nil {
				return err
			}
			return repo.ApplyReturned(ctx, res.Event)
		})

		require.ErrorIs(t, err, tt.wantErr)
		rows := testsqlcgen.New(suite.Reader)
		loans, err := rows.ListLoansForTest(ctx)
		require.NoError(t, err)
		baseEvents, err := rows.ListLoanBaseEventsForTest(ctx)
		require.NoError(t, err)
		returnedEvents, err := rows.ListLoanReturnedEventsForTest(ctx)
		require.NoError(t, err)
		assert.Equal(t, tt.wantLoans, loans)
		assert.Equal(t, tt.wantBaseEvents, baseEvents)
		assert.Equal(t, tt.wantReturnedEvents, returnedEvents)
		assert.Equal(t, before, dbassert.RowDigestsExcept(t, suite.Reader, excluded...))
	})
}
```

`loanL001` はファイルスコープの `const`（`"0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f01"`）で、変換はテスト関数の中で一度だけ行うので、helper 関数も、同じ変換を繰り返す無名関数も要らない。`suite.Reader` は時刻の列を UTC で読むように組んであるので、期待の時刻も UTC で書けば行の型のまま比べられる。

同じ本を二人が同時に借りる BDD は、二つのトランザクションでそれぞれ `FindBorrower` まで進め、一つ目の `ApplyLent` を確定させた後に二つ目の `ApplyLent` を呼び、`domain.ErrBookOnLoan` と、貸出の行が一行だけであることを確かめる。

`RowDigestsExcept` は対象外のテーブルを除き、行全体を安定した順序で直列化してテーブルごとのハッシュを返す。同じ行が複数ある場合も件数分を含める。
