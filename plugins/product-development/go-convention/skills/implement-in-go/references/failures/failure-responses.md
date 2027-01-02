# 失敗の種類から応答と既定ログレベルを決める

## 応答とログレベルの対応表

一つの失敗を `failure.Of` で一度だけ判定し、応答もログもその結果から作る。`internal/crosscutting/failure` に置く。種類を足し忘れた対応表は、`closedtypes` が止める。

拒否が重なったときも、**応答には相手に知らせてよい理由だけを載せる。** `failure.Of` は失敗の理由をすべて調べ、いずれかの理由に `exceptions` で `shownAs` が指定されていれば、そのエラーに基づく応答で応答全体を置き換える。`errors.Reasons` の先頭の理由だけで例外を判定すると、応答に載るほかの理由や、成否の確認方法を案内する文面から、隠すべき事実が呼び出し元に伝わるためである。置き換えが無ければ、公開できる理由から `Kind` 順で応答の代表を選ぶ。元の理由はログで確認する。引き受けるのは、呼び出し元が一度に受け取れる理由が減ることである。

`table` は[失敗の種類](../../../../internal/failure-kinds/SKILL.md)の表、`Failure.Level` は[処理の結末に応じたログレベルの規則](../../../../internal/operation-logs/SKILL.md)を写したものである。

package を初めて作る時は、見本の [`failure.go`](../../assets/examples/internal/crosscutting/failure/failure.go) を写す。見本の `exceptions` は空なので、例外は次の形で足す。

```go
// exceptions は、理由コードで指した例外のすべてである。ほかの場所では変えない。
var exceptions = map[string]exception{
	"loan_of_another_user": {
		shownAs: errors.Define(errors.ErrNotFound, "loan_not_found", "貸出が無い"),
		why:     "他人の貸出があることを知らせない",
	},
}
```
