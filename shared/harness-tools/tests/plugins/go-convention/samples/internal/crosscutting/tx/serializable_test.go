package tx_test

import (
	"context"
	"log/slog"
	"strings"
	"sync"
	"testing"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgproto3"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"

	"example.com/library/internal/crosscutting/errors"
	"example.com/library/internal/crosscutting/rdb"
	"example.com/library/internal/crosscutting/tx"
)

// withdraw は、10 を引き出す。二つの合計が 40 に足りなければ、手数料の 1 も引く。読んだ後に、割り込みを一度だけ動かす。
func (b balances) withdraw(t *testing.T, level tx.Isolation, interrupt func()) {
	t.Helper()
	interrupt = sync.OnceFunc(interrupt)
	b.run(t, level, func(ctx context.Context) error {
		read, err := b.both(ctx)
		if err != nil {
			return err
		}
		interrupt()
		if read[0]+read[1] < 40 {
			return execute(ctx, "UPDATE "+b.table+" SET n = n - 11 WHERE id = 1")
		}
		return execute(ctx, "UPDATE "+b.table+" SET n = n - 10 WHERE id = 1")
	})
}

// impossible は、手数料の付いた引き出しと、入金の後で引き出しの前の残高が、両立したかを返す。
// 手数料が付くのは入金より前に引き出した時だけなので、どの順に一つずつ動かしても両立しない。
func (b balances) impossible(t *testing.T, seen [2]int) bool {
	t.Helper()
	return seen == [2]int{10, 40} && b.stored(t, "SELECT min(n)") == -1
}

// refusing は、引き出しと入金の間に、残高を見て拒否を error で返す Run を挟む。読む前と後に、別の SQL を実行する。
func refusing(before, after string) func(t *testing.T, b balances, level tx.Isolation) bool {
	return func(t *testing.T, b balances, level tx.Isolation) bool {
		t.Helper()
		_, err := b.pool.Exec(t.Context(), "DROP TABLE IF EXISTS "+b.table+"_other; CREATE TABLE "+b.table+"_other (n int)")
		require.NoError(t, err)
		refusal := errors.Define(errors.ErrPrecondition, "refused", "断る")
		var seen [2]int
		b.withdraw(t, level, func() {
			b.deposit(t, level)
			_, err := b.manager.Run(t.Context(), tx.Options{Isolation: level}, func(ctx context.Context) (_ int, err error) {
				if err := execute(ctx, strings.ReplaceAll(before, "{table}", b.table)); err != nil {
					return 0, err
				}
				if seen, err = b.both(ctx); err != nil {
					return 0, err
				}
				if err := execute(ctx, strings.ReplaceAll(after, "{table}", b.table)); err != nil {
					return 0, err
				}
				return 0, refusal
			})
			assert.ErrorIs(t, err, refusal)
		})
		var left int
		require.NoError(t, b.pool.QueryRow(t.Context(), "SELECT count(*) FROM "+b.table+"_other").Scan(&left))
		assert.Zero(t, left)
		return b.impossible(t, seen)
	}
}

// TestSerializableIsolation は、低いレベルで起きる異常が、どれも SERIALIZABLE では起きないことを確かめる。
func TestSerializableIsolation(t *testing.T) {
	t.Parallel()
	checkAnomalies(t, append(snapshotAnomalies(), []anomaly{
		{
			id:   "d74f03",
			name: "互いに相手の行を読んで自分の行を変えると、SERIALIZABLE だけが防ぐ",
			description: `Given: もう一方が 0 でない時だけ、自分を 0 にできる
When: 二つの Run が、互いの変更の前に両方を読み、別々の行を 0 にする
Then: SERIALIZABLE だけが、両方とも 0 になることを防ぐ`,
			happens: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				leave := func(id string, interrupt func()) {
					interrupt = sync.OnceFunc(interrupt)
					b.run(t, level, func(ctx context.Context) error {
						read, err := b.both(ctx)
						if err != nil || read[0] == 0 || read[1] == 0 {
							return err
						}
						interrupt()
						return execute(ctx, "UPDATE "+b.table+" SET n = 0 WHERE id = "+id)
					})
				}
				leave("1", func() { leave("2", func() {}) })
				return b.stored(t, "SELECT max(n)") == 0
			},
			want: []string{"READ COMMITTED", "REPEATABLE READ"},
		},
		{
			id:   "d74f04",
			name: "まだ無い行を数えて足すと、SERIALIZABLE だけが上限を守る",
			description: `Given: 足せる行は一つだけで、まだ無い
When: 二つの Run が、互いの追加の前に数え、別々の行を足す
Then: SERIALIZABLE だけが、二つ入ることを防ぐ`,
			happens: func(t *testing.T, b balances, level tx.Isolation) bool {
				t.Helper()
				reserve := func(id string, interrupt func()) {
					interrupt = sync.OnceFunc(interrupt)
					b.run(t, level, func(ctx context.Context) error {
						taken, err := query(ctx, "SELECT count(*) FROM "+b.table+" WHERE id > 2")
						if err != nil || taken > 0 {
							return err
						}
						interrupt()
						return execute(ctx, "INSERT INTO "+b.table+" VALUES ("+id+", 0)")
					})
				}
				reserve("3", func() { reserve("4", func() {}) })
				return b.stored(t, "SELECT count(*)") == 4
			},
			want: []string{"READ COMMITTED", "REPEATABLE READ"},
		},
		{
			id:   "d74f05",
			name: "error で返した拒否も、SERIALIZABLE なら、起こりえない組み合わせから決まらない",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、別の Run が残高を見て拒否を error で返した後に、引き出しが手数料を引く
Then: SERIALIZABLE だけが、拒否の根拠と手数料が両立することを防ぐ`,
			happens: refusing("SELECT 1", "SELECT 1"),
			want:    []string{"READ COMMITTED", "REPEATABLE READ"},
		},
		{
			id:   "d74f20",
			name: "無関係な行を書いてから読んだ拒否でも、同じである",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、別の Run が無関係な行を書いてから残高を読み、拒否を返した後に、引き出しが手数料を引く
Then: SERIALIZABLE だけが、拒否の根拠と手数料が両立することを防ぐ
  And: 無関係な行は残らない`,
			happens: refusing("INSERT INTO {table}_other VALUES (1)", "SELECT 1"),
			want:    []string{"READ COMMITTED", "REPEATABLE READ"},
		},
		{
			id:   "d74f21",
			name: "読んでから無関係な行を書いた拒否でも、同じである",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、別の Run が残高を読んでから無関係な行を書き、拒否を返した後に、引き出しが手数料を引く
Then: SERIALIZABLE だけが、拒否の根拠と手数料が両立することを防ぐ
  And: 無関係な行は残らない`,
			happens: refusing("SELECT 1", "INSERT INTO {table}_other VALUES (1)"),
			want:    []string{"READ COMMITTED", "REPEATABLE READ"},
		},
	}...), map[string]tx.Isolation{"READ COMMITTED": tx.ReadCommitted, "REPEATABLE READ": tx.RepeatableRead, "SERIALIZABLE": tx.Serializable})
}

// TestSerializableMixedControl は、行をロックして数える決まりを、READ COMMITTED と SERIALIZABLE の経路が一緒に守れるかを確かめる。
func TestSerializableMixedControl(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		lock        string
		others      tx.Isolation
		want        int
	}{
		{
			id:   "d74f22",
			name: "READ COMMITTED の経路が混ざると、上限を超える",
			description: `Given: 足せる行は一つだけで、どちらの Run も親の行をロックしてから数える
When: SERIALIZABLE の Run が始めた後に、READ COMMITTED の Run が足して確定する
Then: SERIALIZABLE の Run が古い件数を数え、二つ入る`,
			lock: "SELECT n FROM {table} WHERE id = 1 FOR UPDATE", others: tx.ReadCommitted, want: 4,
		},
		{
			id:   "d74f23",
			name: "全経路が親の行を更新すれば、上限を守る",
			description: `Given: 足せる行は一つだけで、どちらの Run も親の行を更新してから数える
When: SERIALIZABLE の Run が始めた後に、READ COMMITTED の Run が足して確定する
Then: SERIALIZABLE の Run がやり直し、一つだけ入る`,
			lock: "UPDATE {table} SET n = n WHERE id = 1 RETURNING n", others: tx.ReadCommitted, want: 3,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, suite.NewDatabase(t), "isolation_"+tt.id)

			b.lockAndReserve(t, tx.Serializable, tt.lock, "3", func() { b.lockAndReserve(t, tt.others, tt.lock, "4", func() {}) })

			assert.Equal(t, tt.want, b.stored(t, "SELECT count(*)"))
		})
	}
}

// TestSerializableRead は、書き込みが全部 SERIALIZABLE の時に、読み方ごとに、直列に説明できない答えが返るかを確かめる。
func TestSerializableRead(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		read        func(b balances, ctx context.Context, fn func(context.Context) ([2]int, error)) ([2]int, error)
		want        bool
	}{
		{
			id:   "d74f2c",
			name: "READ UNCOMMITTED の読み取りも、直列に説明できない答えを返しうる",
			description: `Given: 二つの書き込みを SERIALIZABLE で始めた
When: 入金の後、引き出しが確定する前に READ UNCOMMITTED で残高を読む
Then: 読んだ残高と手数料はどの直列順でも両立しない`,
			read: func(b balances, ctx context.Context, _ func(context.Context) ([2]int, error)) ([2]int, error) {
				// 管理 API は READ UNCOMMITTED を公開しない。比較のため DB に直接指定する。
				spec := pgx.TxOptions{IsoLevel: pgx.ReadUncommitted, AccessMode: pgx.ReadOnly}
				reader, err := b.pool.BeginTx(ctx, spec)
				if err != nil {
					return [2]int{}, err
				}
				defer rollbackProbe(reader)
				var seen [2]int
				err = reader.QueryRow(ctx, "SELECT min(n), max(n) FROM "+b.table).Scan(&seen[0], &seen[1])
				if err != nil {
					return [2]int{}, err
				}
				return seen, reader.Commit(ctx)
			},
			want: true,
		},
		{
			id:   "d74f07",
			name: "REPEATABLE READ の Read は、直列に説明できない答えを返しうる",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、Read で両方の残高を読んだ後に、引き出しが手数料を引く
Then: 読んだ残高と手数料は、どの順に一つずつ動かしても両立しない`,
			read: func(b balances, ctx context.Context, fn func(context.Context) ([2]int, error)) ([2]int, error) {
				return b.reader.Read(ctx, tx.Options{Isolation: tx.RepeatableRead}, fn)
			},
			want: true,
		},
		{
			id:   "d74f08",
			name: "SERIALIZABLE の Read は、直列に説明できる答えだけを返す",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、SERIALIZABLE の Read で両方の残高を読んだ後に、引き出しが確定する
Then: 引き出しがやり直され、読んだ残高と両立する`,
			read: func(b balances, ctx context.Context, fn func(context.Context) ([2]int, error)) ([2]int, error) {
				return b.reader.Read(ctx, tx.Options{Isolation: tx.Serializable}, fn)
			},
			want: false,
		},
		{
			id:   "d74f2b",
			name: "READ COMMITTED の Read は、直列に説明できない答えを返しうる",
			description: `Given: 引き出す Run が、入金の前の残高を読んだ
When: 入金が確定し、Read で両方の残高を読んだ後に、引き出しが手数料を引く
Then: 読んだ残高と手数料は、どの順に一つずつ動かしても両立しない`,
			read: func(b balances, ctx context.Context, fn func(context.Context) ([2]int, error)) ([2]int, error) {
				return b.reader.Read(ctx, tx.Options{Isolation: tx.ReadCommitted}, fn)
			},
			want: true,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, suite.NewDatabase(t), "isolation_"+tt.id)
			var seen [2]int

			b.withdraw(t, tx.Serializable, func() {
				b.deposit(t, tx.Serializable)
				var err error
				seen, err = tt.read(b, t.Context(), b.both)
				assert.NoError(t, err)
			})

			assert.Equal(t, [2]int{10, 40}, seen)
			assert.Equal(t, tt.want, b.impossible(t, seen))
		})
	}
}

// TestSerializableUniqueKey は、SERIALIZABLE で一意のキーを足す経路が、先に行の有無を読むかで、答えが変わることを確かめる。
func TestSerializableUniqueKey(t *testing.T) {
	t.Parallel()
	duplicated := errors.Define(errors.ErrAlreadyExists, "duplicated", "すでにある")
	tests := []struct {
		id          string
		name        string
		description string
		look        bool
		wantErr     error
	}{
		{
			id:   "d74f09",
			name: "どちらも先に読まなければ、一つずつ動かせば起きない重複が届く",
			description: `Given: 残高が10の時だけキーを足す Run が、残高を読んだ
When: 別の Run が残高を変えて同じキーを足し、確定してから、キーを足す
Then: 残高を見れば足さなかったはずなのに、重複として拒まれる`,
			look: false, wantErr: duplicated,
		},
		{
			id:   "d74f0a",
			name: "どちらも先に読めば、やり直して、正しい答えになる",
			description: `Given: 残高が10の時だけキーを足す Run が、残高を読んだ
When: 別の Run が残高を変えて同じキーを足し、確定してから、キーの有無を読んで足す
Then: 初めからやり直し、残高が10でないので足さない`,
			look: true, wantErr: nil,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, suite.NewDatabase(t), "isolation_"+tt.id)
			_, err := b.pool.Exec(t.Context(), "DROP TABLE IF EXISTS "+b.table+"_key; CREATE TABLE "+b.table+"_key (id int PRIMARY KEY)")
			require.NoError(t, err)
			add := func(ctx context.Context) error {
				if tt.look {
					if _, err := query(ctx, "SELECT count(*) FROM "+b.table+"_key WHERE id = 3"); err != nil {
						return err
					}
				}
				executor, err := rdb.ExecutorFromContext(ctx)
				if err != nil {
					return err
				}
				_, err = executor.Exec(ctx, "INSERT INTO "+b.table+"_key VALUES (3)")
				return rdb.Translate(ctx, err, rdb.Constraints{b.table + "_key_pkey": duplicated})
			}
			interrupt := sync.OnceFunc(func() {
				b.run(t, tx.Serializable, func(ctx context.Context) error {
					if err := execute(ctx, "UPDATE "+b.table+" SET n = 11 WHERE id = 1"); err != nil {
						return err
					}
					return add(ctx)
				})
			})

			_, err = b.manager.Run(t.Context(), tx.Options{Isolation: tx.Serializable}, func(ctx context.Context) (int, error) {
				n, err := b.get(ctx, "1")
				if err != nil || n != 10 {
					return 0, err
				}
				interrupt()
				return 0, add(ctx)
			})

			require.ErrorIs(t, err, tt.wantErr)
		})
	}
}

// TestSerializableReadReadOnly は、SERIALIZABLE の Read の中で書けないことを確かめる。
func TestSerializableReadReadOnly(t *testing.T) {
	t.Parallel()
	b := newBalances(t, suite.NewDatabase(t), "isolation_read_only")

	_, err := b.reader.Read(t.Context(), tx.Options{Isolation: tx.Serializable}, func(ctx context.Context) (int, error) {
		return 0, execute(ctx, "INSERT INTO "+b.table+" VALUES (3, 0)")
	})

	assert.Equal(t, "25006", rdb.SQLState(err))
	assert.Equal(t, 2, b.stored(t, "SELECT count(*)"))
}

func TestSerializableIgnoresSessionDefaults(t *testing.T) {
	t.Parallel()
	checkStarted(t, []started{
		{
			id: "d74f27", name: "Run の SERIALIZABLE", start: startRun(tx.Serializable), want: "serializable off off",
			description: "Given: 接続の既定が、選ぶ性質と違う\nWhen: Serializable の Run を始める\nThen: SERIALIZABLE、READ WRITE、NOT DEFERRABLE で動く",
		},
		{
			id: "d74f29", name: "Read の SERIALIZABLE", start: startRead(tx.Serializable), want: "serializable on off",
			description: "Given: 接続の既定が、選ぶ性質と違う\nWhen: SERIALIZABLE の Read を始める\nThen: SERIALIZABLE、READ ONLY、NOT DEFERRABLE で動く",
		},
	})
}

func TestSerializableRejected(t *testing.T) {
	t.Parallel()
	checkRejections(t, []rejection{
		{
			id:   "a41c14",
			name: "コミットが通ったら、拒否を返す",
			description: `Given: SERIALIZABLE で読んで、処理が拒否を返す
When: コミットが成功する
Then: その拒否が返る`,
			isolation: tx.Serializable,
			answer:    func(int) ([]pgproto3.BackendMessage, bool) { return done("COMMIT", 'I'), false },
			wantCalls: 1, wantRefusal: true, wantErr: errRefusal, wantLog: false,
		},
		{
			id:   "a41c15",
			name: "読んだ組み合わせが取り消されたら、初めからやり直す",
			description: `Given: SERIALIZABLE で読んで、処理が拒否を返す
When: 一度目のコミットに 40001 が返り、二度目は成功する
Then: 二度目の拒否が返る
  And: 取り消された拒否の理由コードを記録する`,
			isolation: tx.Serializable,
			answer: func(commit int) ([]pgproto3.BackendMessage, bool) {
				if commit == 1 {
					return refused("ERROR", "40001"), false
				}
				return done("COMMIT", 'I'), false
			},
			wantCalls: 2, wantRefusal: true, wantErr: errRefusal, wantLog: true,
		},
		{
			id:   "a41c16",
			name: "SERIALIZABLE で確かめられなければ、拒否と答えない",
			description: `Given: SERIALIZABLE で読んで、処理が拒否を返す
When: コミットの応答の前に接続が切れる
Then: いまは利用できない
  And: 書いたものは残らないので、成否が不明ではない
  And: 元の拒否の理由コードを記録する`,
			isolation: tx.Serializable,
			answer:    func(int) ([]pgproto3.BackendMessage, bool) { return nil, true },
			wantCalls: 1, wantRefusal: false, wantErr: errors.ErrUnavailable, wantLog: true,
		},
	})
}

// TestSerializableKeepsUnknown は、処理が成否不明の印を付けて返した error を、コミットの答えで置き換えないことを確かめる。
func TestSerializableKeepsUnknown(t *testing.T) {
	t.Parallel()
	tests := []struct {
		id          string
		name        string
		description string
		answer      func(commit int) ([]pgproto3.BackendMessage, bool)
	}{
		{
			id: "a41c18", name: "確かめるコミットの前に切れても、印を失わない",
			description: "Given: SERIALIZABLE の処理が、成否不明の印の付いた error を返す\nWhen: コミットを送ると接続が切れる\nThen: 印の付いた元の error が返る",
			answer:      func(int) ([]pgproto3.BackendMessage, bool) { return nil, true },
		},
		{
			id: "a41c19", name: "直列化に失敗しても、印を失わず、やり直さない",
			description: "Given: SERIALIZABLE の処理が、成否不明の印の付いた error を返す\nWhen: コミットに 40001 が返る\nThen: 印の付いた元の error が返り、処理は一度だけ動く",
			answer:      func(int) ([]pgproto3.BackendMessage, bool) { return refused("ERROR", "40001"), false },
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			calls := 0
			cause := errors.OutcomeUnknown(errors.ErrUnavailable)
			sut := tx.NewPostgresManager(server{answer: tt.answer}.start(t), slog.New(slog.DiscardHandler))

			_, err := sut.Run(t.Context(), tx.Options{Isolation: tx.Serializable}, func(context.Context) (int, error) {
				calls++
				return 7, cause
			})

			assert.Equal(t, cause, err)
			assert.Equal(t, 1, calls)
		})
	}
}

// TestSerializableExecutorFromContext は、SERIALIZABLE を要求する口が、違うレベルの中では失敗することを確かめる。
func TestSerializableExecutorFromContext(t *testing.T) {
	t.Parallel()
	type call = func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error)
	run := func(level tx.Isolation) call {
		return func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
			return b.manager.Run(ctx, tx.Options{Isolation: level}, fn)
		}
	}
	tests := []struct {
		id          string
		name        string
		description string
		begin       call
		wantErr     error
	}{
		{
			id: "d74f16", name: "READ COMMITTED の Run では、失敗する",
			description: "Given: READ COMMITTED の Run の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 書いた人の誤りとして、内部エラー",
			begin:       run(tx.ReadCommitted), wantErr: rdb.ErrNotSerializable,
		},
		{
			id: "d74f17", name: "REPEATABLE READ の Run では、失敗する",
			description: "Given: REPEATABLE READ の Run の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 書いた人の誤りとして、内部エラー",
			begin:       run(tx.RepeatableRead), wantErr: rdb.ErrNotSerializable,
		},
		{
			id: "d74f18", name: "Read では、失敗する",
			description: "Given: Read の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 書いた人の誤りとして、内部エラー",
			begin: func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
				return b.reader.Read(ctx, tx.Options{Isolation: tx.RepeatableRead}, fn)
			},
			wantErr: rdb.ErrNotSerializable,
		},
		{
			id: "d74f19", name: "トランザクションの外では、失敗する",
			description: "Given: トランザクションの外にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: トランザクションが無いとして、内部エラー",
			begin: func(_ balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
				return fn(ctx)
			},
			wantErr: rdb.ErrNoTransaction,
		},
		{
			id: "d74f1a", name: "SERIALIZABLE の Run では、取り出せる",
			description: "Given: SERIALIZABLE の Run の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 読める",
			begin:       run(tx.Serializable), wantErr: nil,
		},
		{
			id: "d74f1b", name: "SERIALIZABLE の Read では、取り出せる",
			description: "Given: SERIALIZABLE の Read の中にいる\nWhen: SERIALIZABLE を要求して取り出す\nThen: 読める",
			begin: func(b balances, ctx context.Context, fn func(context.Context) (int, error)) (int, error) {
				return b.reader.Read(ctx, tx.Options{Isolation: tx.Serializable}, fn)
			},
			wantErr: nil,
		},
	}
	for _, tt := range tests {
		t.Run(tt.id+" "+tt.name, func(t *testing.T) {
			t.Parallel()
			b := newBalances(t, suite.NewDatabase(t), "isolation_"+tt.id)

			_, err := tt.begin(b, t.Context(), func(ctx context.Context) (int, error) {
				executor, err := rdb.SerializableExecutorFromContext(ctx)
				if err != nil {
					return 0, err
				}
				var level string
				if err := executor.QueryRow(ctx, "SELECT current_setting('transaction_isolation')").Scan(&level); err != nil {
					return 0, err
				}
				assert.Equal(t, "serializable", level) // 覚えたレベルと、DB の実際のレベルが同じである
				return 0, nil
			})

			require.ErrorIs(t, err, tt.wantErr)
		})
	}
}

func (b balances) both(ctx context.Context) ([2]int, error) {
	first, err := b.get(ctx, "1")
	if err != nil {
		return [2]int{}, err
	}
	second, err := b.get(ctx, "2")
	return [2]int{first, second}, err
}
