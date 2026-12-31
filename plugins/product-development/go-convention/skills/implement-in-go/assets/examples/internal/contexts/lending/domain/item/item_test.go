package item_test

// BDD の資料: docs/lending/問題設定.md

import (
	"slices"
	"testing"
	"time"
	"uuid"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"pgregory.net/rapid"

	"example.com/library/internal/contexts/lending/domain/event"
	"example.com/library/internal/contexts/lending/domain/item"
	"example.com/library/internal/contexts/lending/domain/vo"
	sharedvo "example.com/library/internal/shared/vo"
)

// jst は、日本時間の2026年10月の時刻である。
func jst(day, hour, minute int) time.Time {
	return time.Date(2026, 10, day, hour-9, minute, 0, 0, time.UTC)
}

func number(t require.TestingT, n int) vo.LoanNumber {
	got, err := vo.NewLoanNumber(n)
	require.NoError(t, err)
	return got
}

func TestItem(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	itemB := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f13"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	memberB := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f12"))
	lent := func(n int, member sharedvo.MemberID, at time.Time, due int) event.Lent {
		return event.NewLent(itemA, number(t, n), member, vo.NewLentAt(at), vo.NewDue(time.Date(2026, 10, due, 0, 0, 0, 0, time.UTC)))
	}
	returned := func(n int, at time.Time) event.Returned {
		return event.NewReturned(itemA, number(t, n), vo.NewReturnedAt(at))
	}
	lend := func(borrowed event.Borrowed) func(item.Item) (any, error) {
		return func(i item.Item) (any, error) { return i.Lend(borrowed) }
	}
	giveBack := func(at vo.ReturnedAt) func(item.Item) (any, error) {
		return func(i item.Item) (any, error) { return i.Return(at) }
	}
	empty := event.NewHistory(nil, nil)
	lentToA := event.NewHistory([]event.Lent{lent(1, memberA, jst(1, 10, 0), 15)}, nil)
	returnedByA := event.NewHistory([]event.Lent{lent(1, memberA, jst(1, 10, 0), 15)}, []event.Returned{returned(1, jst(8, 10, 0))})

	tests := []struct {
		id, name, description string
		history               event.History // Given
		when                  func(item.Item) (any, error)
		want                  any
		wantErr               error
	}{
		{
			id: "BDD-LENDING-001", name: "空きの蔵書を借りると、14日後が返却期限になる",
			description: `Given: 蔵書Aは空き
When: 利用者Aが10月1日に蔵書Aを借りる
Then: 蔵書Aは利用者Aに貸出中になり、返却期限は10月15日である`,
			history: empty, when: lend(event.NewBorrowed(memberA, itemA, vo.NewLentAt(jst(1, 10, 0)))),
			want: lent(1, memberA, jst(1, 10, 0), 15),
		},
		{
			id: "20c7e7", name: "返された蔵書を貸すと、貸出の番号が一つ進む",
			description: `Given: 蔵書Aは一度貸して、10月8日に返された
When: 利用者Bが、返されたのと同じ時刻に蔵書Aを借りる
Then: 二回目の貸出になる`,
			history: returnedByA, when: lend(event.NewBorrowed(memberB, itemA, vo.NewLentAt(jst(8, 10, 0)))),
			want: lent(2, memberB, jst(8, 10, 0), 22),
		},
		{
			id: "BDD-LENDING-004", name: "貸出中の蔵書は借りられない",
			description: `Given: 蔵書Aは利用者Bに貸出中
When: 利用者Aが蔵書Aを借りる
Then: 貸出中で断る`,
			history: event.NewHistory([]event.Lent{lent(1, memberB, jst(1, 10, 0), 15)}, nil),
			when:    lend(event.NewBorrowed(memberA, itemA, vo.NewLentAt(jst(2, 10, 0)))), wantErr: item.ErrItemOnLoan,
		},
		{
			id: "BDD-LENDING-007", name: "貸出中の蔵書を返すと、空きになる",
			description: `Given: 蔵書Aは貸出中
When: 蔵書Aを返す
Then: 蔵書Aは空きになる`,
			history: lentToA, when: giveBack(vo.NewReturnedAt(jst(8, 10, 0))), want: returned(1, jst(8, 10, 0)),
		},
		{
			id: "BDD-LENDING-008", name: "空きの蔵書は返せない",
			description: `Given: 蔵書Aは空き
When: 蔵書Aを返す
Then: 貸出中でないので断る`,
			history: empty, when: giveBack(vo.NewReturnedAt(jst(8, 10, 0))), wantErr: item.ErrItemNotOnLoan,
		},
		{
			id: "BDD-LENDING-016", name: "遅れて返すと、返した日の7日後までが罰則期間になる",
			description: `Given: 蔵書Aは利用者Aに貸出中で、返却期限は10月15日である
When: 10月20日に蔵書Aを返す
Then: 蔵書Aは空きになり、罰則期間の最後の日は10月27日である`,
			history: lentToA, when: giveBack(vo.NewReturnedAt(jst(20, 10, 0))),
			want: event.NewLateReturned(itemA, vo.FirstLoanNumber(), vo.NewReturnedAt(jst(20, 10, 0)), vo.NewPenalty(time.Date(2026, 10, 27, 0, 0, 0, 0, time.UTC))),
		},
		{
			id: "BDD-LENDING-017", name: "返却期限の日の当日に返せば、罰則は無い",
			description: `Given: 蔵書Aは利用者Aに貸出中で、返却期限は10月15日である
When: 10月15日に蔵書Aを返す
Then: 蔵書Aは空きになり、罰則期間は無い`,
			history: lentToA, when: giveBack(vo.NewReturnedAt(jst(15, 23, 59))), want: returned(1, jst(15, 23, 59)),
		},
		{
			id: "BDD-LENDING-024", name: "遅れて処理された返却は、後から始まった貸出を終わらせない",
			description: `Given: 貸出機が、蔵書Aを返す操作を10月8日の10時に始めた
And: その処理が進む前に、別の貸出機で蔵書Aが返され、利用者Bが10時1分に蔵書Aを借りた
When: 10時に始めた操作を処理する
Then: 先に変わったと断り、蔵書Aは利用者Bに貸出中のままである`,
			history: event.NewHistory([]event.Lent{lent(1, memberA, jst(1, 10, 0), 15), lent(2, memberB, jst(8, 10, 1), 22)}, []event.Returned{returned(1, jst(8, 10, 0))}),
			when:    giveBack(vo.NewReturnedAt(jst(8, 10, 0))), wantErr: item.ErrItemChanged,
		},
		{
			id: "20c7e8", name: "最後の返却より前に始めた操作では貸さない",
			description: `Given: 蔵書Aは、10月8日の10時に返された
When: 9時59分に始めた、借りる操作を処理する
Then: 先に変わったと断る`,
			history: returnedByA, when: lend(event.NewBorrowed(memberB, itemA, vo.NewLentAt(jst(8, 9, 59)))), wantErr: item.ErrItemChanged,
		},
		{
			id: "20c7ed", name: "貸した時刻と同じ時刻には返さない",
			description: `Given: 蔵書Aは、10月1日の10時に貸した
When: 同じ10時に始めた、返す操作を処理する
Then: 貸すより前に始めた返却かもしれないので、先に変わったと断る`,
			history: lentToA, when: giveBack(vo.NewReturnedAt(jst(1, 10, 0))), wantErr: item.ErrItemChanged,
		},
		{
			id: "20c7e3", name: "借り手が借りたことを渡し忘れたら貸さない",
			description: `Given: 蔵書Aは空き
When: 借り手が借りたことを渡さずに貸す
Then: 内部の誤りとして断る`,
			history: empty, when: lend(event.Borrowed{}), wantErr: item.ErrMissingBorrowed,
		},
		{
			id: "20c7ea", name: "借り手が別の蔵書を借りたのなら、空きでも貸さない",
			description: `Given: 蔵書Aは空き
And: 利用者Aが借りたのは蔵書Bである
When: それを蔵書Aに渡す
Then: 内部の誤りとして断る`,
			history: empty, when: lend(event.NewBorrowed(memberA, itemB, vo.NewLentAt(jst(1, 10, 0)))), wantErr: item.ErrOtherItem,
		},
		{
			id: "20c7eb", name: "借り手が別の蔵書を借りたのなら、貸出中とは答えない",
			description: `Given: 蔵書Aは貸出中
And: 利用者Bが借りたのは蔵書Bである
When: それを蔵書Aに渡す
Then: 内部の誤りとして断る`,
			history: lentToA, when: lend(event.NewBorrowed(memberB, itemB, vo.NewLentAt(jst(2, 10, 0)))), wantErr: item.ErrOtherItem,
		},
		{
			id: "20c7e6", name: "貸した時刻が無ければ貸さない",
			description: `Given: 蔵書Aは空き
When: 貸した時刻を渡さずに借りる
Then: 内部の誤りとして断る`,
			history: empty, when: lend(event.NewBorrowed(memberA, itemA, vo.LentAt{})), wantErr: item.ErrMissingTime,
		},
		{
			id: "20c7e9", name: "返した時刻が無ければ返さない",
			description: `Given: 蔵書Aは貸出中
When: 返した時刻を渡さずに返す
Then: 内部の誤りとして断る`,
			history: lentToA, when: giveBack(vo.ReturnedAt{}), wantErr: item.ErrMissingTime,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			current, inconsistencies := item.Restore(itemA, tt.history)
			require.Empty(t, inconsistencies)
			got, err := tt.when(current)
			if tt.wantErr != nil {
				require.ErrorIs(t, err, tt.wantErr)
				assert.Zero(t, got)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, tt.want, got)
		})
	}

	t.Run("20c7ec 同じ「借りたこと」を二度使っても、二度目は貸出中で断る", func(t *testing.T) {
		t.Parallel()
		borrowed := event.NewBorrowed(memberA, itemA, vo.NewLentAt(jst(1, 10, 0)))
		free, _ := item.Restore(itemA, empty)
		first, err := free.Lend(borrowed)
		require.NoError(t, err)
		onLoan, _ := item.Restore(itemA, event.NewHistory([]event.Lent{first}, nil))

		_, err = onLoan.Lend(borrowed)

		require.ErrorIs(t, err, item.ErrItemOnLoan)
	})

	t.Run("5be07a INV-01 起きたことを足して復元すると、次の状態になる", func(t *testing.T) {
		t.Parallel()
		// 根拠: 決まり2「貸せるのは、空きの蔵書だけである」、決まり3「返せるのは、貸出中の蔵書だけである」、決まり12「操作を始めた時刻より後に起きたことを前提に、貸したり返したりしない」。
		seen := map[string]int{}
		rapid.Check(t, func(t *rapid.T) {
			var lents []event.Lent
			var returns []event.Returned
			last := jst(1, 0, 0)
			current := 0 // モデルの状態: いまの貸出の番号。0 なら空き
			restore := func(t *rapid.T) item.Item {
				// 行を読む順で答えが変わらないことも、ここで確かめる。
				got, inconsistencies := item.Restore(itemA, event.NewHistory(rapid.Permutation(lents).Draw(t, "lents"), rapid.Permutation(returns).Draw(t, "returns")))
				require.Empty(t, inconsistencies)
				return got
			}
			when := func(t *rapid.T) time.Time {
				return last.Add(time.Duration(rapid.IntRange(-12, 24*20).Draw(t, "hours")) * time.Hour)
			}
			t.Repeat(map[string]func(*rapid.T){
				"貸す": func(t *rapid.T) {
					n, at := len(lents)+1, when(t)
					got, err := restore(t).Lend(event.NewBorrowed(memberA, itemA, vo.NewLentAt(at)))
					switch {
					case current != 0:
						require.ErrorIs(t, err, item.ErrItemOnLoan)
						seen["貸出中で断る"]++
					case len(lents) > 0 && at.Before(last):
						require.ErrorIs(t, err, item.ErrItemChanged)
						seen["貸出を、先に変わったと断る"]++
					default:
						require.NoError(t, err)
						require.Equal(t, number(t, n), got.Number())
						lents, last, current = append(lents, got), at, n
						seen["貸す"]++
					}
				},
				"返す": func(t *rapid.T) {
					at := when(t)
					got, err := restore(t).Return(vo.NewReturnedAt(at))
					switch {
					case current == 0:
						require.ErrorIs(t, err, item.ErrItemNotOnLoan)
						seen["空きで断る"]++
					case !at.After(last):
						require.ErrorIs(t, err, item.ErrItemChanged)
						seen["返却を、先に変わったと断る"]++
					default:
						require.NoError(t, err)
						require.Equal(t, number(t, current), got.Number())
						returns, last, current = append(returns, got), at, 0
						seen["返す"]++
					}
				},
			})
		})
		for _, answer := range []string{"貸す", "貸出中で断る", "貸出を、先に変わったと断る", "返す", "空きで断る", "返却を、先に変わったと断る"} {
			assert.Positive(t, seen[answer], answer)
		}
	})
}

func TestRestore(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	lent := func(t require.TestingT, n int, at time.Time) event.Lent {
		return event.NewLent(itemA, number(t, n), memberA, vo.NewLentAt(at), vo.NewLentAt(at).Due())
	}
	returned := func(t require.TestingT, n int, at time.Time) event.Returned {
		return event.NewReturned(itemA, number(t, n), vo.NewReturnedAt(at))
	}
	found := func(n int, problem event.Problem) event.Inconsistency {
		return event.NewInconsistency(number(t, n), problem)
	}
	tests := []struct {
		id, name, description string
		lents                 []event.Lent
		returns               []event.Returned
		want                  []event.Inconsistency
		wantLoan              int // 返す対象の貸出。0 なら空き
	}{
		{
			id: "9c41d1", name: "返していない貸出が二つあれば、番号の大きいほうを返す対象にする",
			description: `Given: 蔵書Aに、返していない貸出が二つある
When: 蔵書Aを復元する
Then: 二回目の貸出の貸出中になり、一回目の貸出をおかしい所として返す`,
			lents: []event.Lent{lent(t, 1, jst(1, 10, 0)), lent(t, 2, jst(2, 10, 0))},
			want:  []event.Inconsistency{found(1, event.ProblemOpenTwice)}, wantLoan: 2,
		},
		{
			id: "9c41d2", name: "貸出の番号が抜けていれば、知らせる",
			description: `Given: 蔵書Aの貸出の番号が、2から始まっている
When: 蔵書Aを復元する
Then: 貸出中になり、番号の抜けを返す`,
			lents: []event.Lent{lent(t, 2, jst(1, 10, 0))},
			want:  []event.Inconsistency{found(2, event.ProblemNumberSkipped)}, wantLoan: 2,
		},
		{
			id: "9c41d3", name: "貸した時刻より前に返していれば、知らせる",
			description: `Given: 蔵書Aを、貸した時刻より前に返した記録がある
When: 蔵書Aを復元する
Then: 空きになり、時刻の逆転を返す`,
			lents: []event.Lent{lent(t, 1, jst(2, 10, 0))}, returns: []event.Returned{returned(t, 1, jst(1, 10, 0))},
			want: []event.Inconsistency{found(1, event.ProblemTimeReversed)},
		},
		{
			id: "9c41d6", name: "返さないまま貸した次の貸出が、先に返されていても、知らせる",
			description: `Given: 蔵書Aの一回目の貸出を返さないまま、二回目を貸し、二回目だけが返された
When: 蔵書Aを復元する
Then: 一回目の貸出の貸出中になり、それをおかしい所として返す`,
			lents: []event.Lent{lent(t, 1, jst(1, 10, 0)), lent(t, 2, jst(2, 10, 0))}, returns: []event.Returned{returned(t, 2, jst(3, 10, 0))},
			want: []event.Inconsistency{found(1, event.ProblemOpenTwice)}, wantLoan: 1,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			got, inconsistencies := item.Restore(itemA, event.NewHistory(tt.lents, tt.returns))
			assert.Equal(t, tt.want, inconsistencies)
			evt, err := got.Return(vo.NewReturnedAt(jst(9, 10, 0)))
			if tt.wantLoan == 0 {
				require.ErrorIs(t, err, item.ErrItemNotOnLoan)
				return
			}
			require.NoError(t, err)
			assert.Equal(t, number(t, tt.wantLoan), evt.Number())
		})
	}

	t.Run("9c41e0 INV-02 番号や時刻がおかしい記録からも復元し、返していない貸出があれば貸出中になる", func(t *testing.T) {
		t.Parallel()
		// 根拠: 決まり6「返すのは、だれでも、いつでもよい」。記録がおかしくても、返却は受け付ける。
		var open, available int
		rapid.Check(t, func(t *rapid.T) {
			when := rapid.Map(rapid.IntRange(0, 500), func(hour int) time.Time { return jst(1, hour, 0) })
			var lents []event.Lent
			var returns []event.Returned
			var unreturned []int
			// 番号の重なりと、対になる貸出の無い返却は、表に入らないので混ぜない。
			numbers := rapid.SliceOfNDistinct(rapid.IntRange(1, 8), 0, 6, rapid.ID).Draw(t, "lents")
			for _, n := range numbers {
				lents = append(lents, lent(t, n, when.Draw(t, "at")))
				if rapid.Bool().Draw(t, "returned") {
					returns = append(returns, returned(t, n, when.Draw(t, "at")))
				} else {
					unreturned = append(unreturned, n)
				}
			}

			got, inconsistencies := item.Restore(itemA, event.NewHistory(lents, returns))

			var twice, wantTwice []vo.LoanNumber
			for _, inconsistency := range inconsistencies {
				if inconsistency.Problem() == event.ProblemOpenTwice {
					twice = append(twice, inconsistency.Number())
				}
			}
			for _, n := range unreturned {
				if n < slices.Max(numbers) { // 返していないのに、次を貸している
					wantTwice = append(wantTwice, number(t, n))
				}
			}
			require.ElementsMatch(t, wantTwice, twice)
			evt, err := got.Return(vo.NewReturnedAt(jst(1, 501, 0)))
			if len(unreturned) == 0 {
				require.ErrorIs(t, err, item.ErrItemNotOnLoan)
				available++
				return
			}
			require.NoError(t, err)
			require.Equal(t, number(t, slices.Max(unreturned)), evt.Number())
			open++
		})
		assert.Positive(t, open)
		assert.Positive(t, available)
	})
}

func TestRestoreUntil(t *testing.T) {
	t.Parallel()
	itemA := sharedvo.NewItemIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f03"))
	memberA := sharedvo.NewMemberIDFromUUID(uuid.MustParse("0193a3c1-7a4e-7c2e-9f10-5b8d2e6a4f02"))
	lentAt := vo.NewLentAt(jst(1, 10, 0))
	history := event.NewHistory(
		[]event.Lent{event.NewLent(itemA, vo.FirstLoanNumber(), memberA, lentAt, lentAt.Due())},
		[]event.Returned{event.NewReturned(itemA, vo.FirstLoanNumber(), vo.NewReturnedAt(jst(8, 10, 0)))},
	)
	tests := []struct {
		id, name, description string
		at                    time.Time
		wantOnLoan            bool
	}{
		{
			id: "BDD-LENDING-025", name: "過去の時点の蔵書の状態に答えられる",
			description: `Given: 蔵書Aは、10月1日に利用者Aが借り、10月8日に返した
When: 10月5日の時点の蔵書Aを調べる
Then: 蔵書Aは貸出中だった`,
			at: jst(5, 0, 0), wantOnLoan: true,
		},
		{
			id: "9c41f1", name: "借りる直前は、空きだった",
			description: `Given: 蔵書Aは、10月1日に利用者Aが借り、10月8日に返した
When: 借りる1分前の時点の蔵書Aを調べる
Then: 蔵書Aは空きだった`,
			at: jst(1, 9, 59), wantOnLoan: false,
		},
		{
			id: "9c41f2", name: "借りた時刻には、貸出中だった",
			description: `Given: 蔵書Aは、10月1日に利用者Aが借り、10月8日に返した
When: 借りた時刻の時点の蔵書Aを調べる
Then: 蔵書Aは貸出中だった`,
			at: jst(1, 10, 0), wantOnLoan: true,
		},
		{
			id: "9c41f3", name: "返した時刻には、空きだった",
			description: `Given: 蔵書Aは、10月1日に利用者Aが借り、10月8日に返した
When: 返した時刻の時点の蔵書Aを調べる
Then: 蔵書Aは空きだった`,
			at: jst(8, 10, 0), wantOnLoan: false,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			past, inconsistencies := item.Restore(itemA, history.Until(tt.at))
			require.Empty(t, inconsistencies)
			_, err := past.Lend(event.NewBorrowed(memberA, itemA, vo.NewLentAt(jst(9, 10, 0))))
			if tt.wantOnLoan {
				require.ErrorIs(t, err, item.ErrItemOnLoan)
				return
			}
			require.NoError(t, err)
		})
	}
}
