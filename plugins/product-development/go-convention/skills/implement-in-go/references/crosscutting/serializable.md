# 最後の手段の SERIALIZABLE を選んだ時に、足すものをそろえる

**最後の手段である。** [守る仕組みを選ぶ順](../../../../internal/concurrency-control/SKILL.md)のほかのどれでも守れない理由を、分離レベルの変数のコメントに書き残せる時だけ選ぶ。

**`SERIALIZABLE` を避ける理由は、その決まりの判定に使うデータを読み書きする全経路で、分離レベルの指定とリトライが必要になることにある。** 決まりを守れるのは、その前提を読む経路と変える経路が、すべて `SERIALIZABLE` の時だけである。一つでも漏れると守れないが、エラーは出ない。後から足す経路も、画面表示のために前提を読む経路も `SERIALIZABLE` にし、どの経路もリトライを引き受ける。次の実装と規約は、`SERIALIZABLE` を採用したコードベースにだけ置く。

`tx` には、パッケージ外で有効な値を新たに作れない型 `tx.Isolation` の値として `tx.Serializable` を足す。`Run` にも `Read` にも渡せる。

```go
package rdb

// ErrNotSerializable は、SERIALIZABLE で守る記録を、違うレベルで読み書きしようとした、書いた人の誤りである。
var ErrNotSerializable = errors.Define(errors.ErrInternal, "tx_not_serializable", "SERIALIZABLE のトランザクションでない")

// SerializableExecutorFromContext は、Serializable で始めた Run か Read の中でだけ、Executor を返す。
func SerializableExecutorFromContext(ctx context.Context) (Executor, error)
```

- **対象の記録を扱うリポジトリと Query は、`rdb.SerializableExecutorFromContext` で executor を取得する。** 違うレベルの中では失敗するので、最初のテストで分かる。使い忘れた経路と、Go を通らない書き込みは見つからない。
- **読み取りも、`Read` に `Serializable` を渡して始める。** ほかのレベルは直列化の検査を受けないので、どの順に一つずつ動かしても起きない組み合わせを返しうる。直列化の検査はコミットで終わるので、読み取った値は `Read` が成功してから使う。トランザクションを開始する文では `NOT DEFERRABLE` を省かない。接続の既定が `DEFERRABLE` なら、書き込み中のトランザクションの終了を待つ。スタンバイでは `SERIALIZABLE` を使えない。
- **拒否も、コミットが通るまで正しいと言えない。** 拒否は error で返す。見本のマネージャーは `fn` の error をそのまま返すので、`Serializable` の時だけ通る処理を足す。`BEGIN` と一緒に置いた SAVEPOINT へ `ROLLBACK TO SAVEPOINT` で戻して書き込みを取り消し、続けて `COMMIT` を送り、読んだものを DB に確かめさせてから error を返す。コミットが失敗したら、トランザクションマネージャーはコミットの失敗理由を返し、業務上の拒否の理由コードを必ず記録する。確かめるのは取り消した後なので、拒否の根拠は、同じ `fn` で書いた行から読まない。
- **一意のキーを足す経路は、全部が、先に行の有無を読む。** 読まない経路が一つでもあると、一つずつ動かせば起きない重複が、一意制約の違反として届きうる。全部が読めば 40001 になり、リトライできる。採番のように、読んだ値から作った値の制約は「同時更新で競合した」に対応させる。

## 同じ操作で SERIALIZABLE と悲観ロックが必要な場合

`SERIALIZABLE` では、悲観ロックを取得した後もロック待ち前のスナップショットで集計する。たとえば、`READ COMMITTED` の別の貸出が10冊目をコミットしても、`SERIALIZABLE` 側は9冊と判定し、合計が11冊になりうる。**`SERIALIZABLE` で守る方の決まりを、制約か悲観ロックに直し、`READ COMMITTED` に戻す。** できない時だけ、悲観ロックで守る決まりの全経路が、親の行をロックでなく更新する。`SERIALIZABLE` の側は 40001 でリトライし、`READ COMMITTED` の側は待った後の冊数を数える。引き受けるのは、親の行への書き込みが増えることである。

## 直列化失敗とリトライの検証

業務のテストは本番と同じ `tx.Options` と、リポジトリのメソッドの呼び出し順を通し、最初の読み取り後に別の `SERIALIZABLE` トランザクションを割り込ませる。業務のテストでは、元の処理と割り込ませた処理の確定した応答と行が決まりに合うことと、一つ下の分離レベルでは決まりを守れないことを確認する。リトライの上限や待機、再実行の契約は[トランザクション管理のテスト](../../../verify-in-go/SKILL.md#どのディレクトリで何をテストするか)で確かめる。同期の手順は [Go のテストの書き方](../../../verify-in-go/SKILL.md#どのテストでも守ること) に従う。

`rdb.SerializableExecutorFromContext` の使い忘れや、同じ `fn` で書いた行を根拠にした拒否は、型でも lint でも検出できないため、レビューで確認する。
