# 最後の手段の SERIALIZABLE を選んだ時に、足すものをそろえる

[`SERIALIZABLE` を選ぶ条件と、全経路に要ること](../../../../internal/concurrency-control/references/serializable.md)を満たした時だけ、ここにある型と処理を足す。守れない理由は、分離レベルの変数のコメントに書く。次の実装と規約は、`SERIALIZABLE` を採用したコードベースにだけ置く。

`tx` には、パッケージ外で有効な値を新たに作れない型 `tx.Isolation` の値として `tx.Serializable` を足す。`Run` にも `Read` にも渡せる。

```go
package rdb

// ErrNotSerializable は、SERIALIZABLE で守る記録を、違うレベルで読み書きしようとした、書いた人の誤りである。
var ErrNotSerializable = errors.Define(errors.ErrInternal, "tx_not_serializable", "SERIALIZABLE のトランザクションでない")

// SerializableExecutorFromContext は、Serializable で始めた Run か Read の中でだけ、Executor を返す。
func SerializableExecutorFromContext(ctx context.Context) (Executor, error)
```

- **対象の記録を扱うリポジトリと Query は、`rdb.SerializableExecutorFromContext` で executor を取得する。** 違うレベルの中では失敗するので、最初のテストで分かる。使い忘れた経路と、Go を通らない書き込みは見つからない。
- **読み取りも、`Read` に `Serializable` を渡して始める。** 直列化の検査はコミットで終わるので、読み取った値は `Read` が成功してから使う。トランザクションを開始する文では `NOT DEFERRABLE` を省かない。接続の既定が `DEFERRABLE` なら、書き込み中のトランザクションの終了を待つ。
- **拒否も、コミットが通ってから返す。** 拒否は error で返す。見本のマネージャーは `fn` の error をそのまま返すので、`Serializable` の時だけ通る処理を足す。`BEGIN` と一緒に置いた SAVEPOINT へ `ROLLBACK TO SAVEPOINT` で戻して書き込みを取り消し、続けて `COMMIT` を送り、読んだものを DB に確かめさせてから error を返す。コミットが `40001` などの競合で失敗したら、その拒否は根拠を確かめられていないので返さず、`fn` の初めからやり直す。やり直しの上限に達したか、ほかの理由で失敗したら、コミットの失敗を返し、確かめられなかった拒否の理由コードはログに残す。確かめるのは取り消した後なので、拒否の根拠は、同じ `fn` で書いた行から読まない。
- **採番のように、読んだ値から作った値の制約は、`rdb.Constraints` で「同時更新で競合した」に対応させる。** 見本のマネージャーは `40001` と `40P01` しかやり直さないので、`Serializable` の時は、この違反も `fn` の初めからやり直す処理を足す。

## 同じ操作で SERIALIZABLE と悲観ロックが必要な場合

[二つの決まりが一つの操作で重なる時の直し方](../../../../internal/concurrency-control/references/serializable.md#悲観ロックで守る決まりと一つの操作で重なる時)に従う。図書館の貸出なら、`READ COMMITTED` の別の貸出が10冊目をコミットしても、`SERIALIZABLE` の側は9冊と判定し、合計が11冊になりうる。

## 直列化失敗とリトライの検証

業務のテストは本番と同じ `tx.Options` と、リポジトリのメソッドの呼び出し順を通し、最初の読み取り後に別の `SERIALIZABLE` トランザクションを割り込ませる。業務のテストでは、元の処理と割り込ませた処理の確定した応答と行が決まりに合うことと、一つ下の分離レベルでは決まりを守れないことを確認する。リトライの上限や待機、再実行の契約は[トランザクション管理のテスト](../../../verify-in-go/SKILL.md#どのディレクトリで何をテストするか)で確かめる。同期の手順は [Go のテストの書き方](../../../verify-in-go/SKILL.md#どのテストでも守ること) に従う。

`rdb.SerializableExecutorFromContext` の使い忘れや、同じ `fn` で書いた行を根拠にした拒否は、型でも lint でも検出できないため、レビューで確認する。
