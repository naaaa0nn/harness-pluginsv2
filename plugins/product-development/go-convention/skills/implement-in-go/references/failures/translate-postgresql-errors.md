# PostgreSQL のエラーを失敗の種類に翻訳する

**知らない外部エラーも、知っている種類に丸めない。** pgx の呼び出し元は、その場でエラーを `rdb.Translate` に通す。種類の無いエラーの応答は[エラーの翻訳](errors.md#3-種類を付け替えるのは外との境界だけにする)が決める。種類を持つエラーは包み直さない。呼び出し側の中断と期限切れは、ctx を見て、依存先の不調と区別する。

## PostgreSQL の翻訳表

`rdb.Translate` は、呼び出し側の ctx が終わっていれば、表を見ずに、その理由（中断か時間切れ）を返す。終わっていなければ、pgx のエラーを、SQLSTATE のコードか先頭二桁のクラスで種類へ翻訳する。

**書き込みの `COMMIT` を送った後の失敗は、この表より先に `tx.Manager` が[不成立の証拠](../crosscutting/transaction-manager.md#1-成立した操作を失敗と答えない)を見て、成否不明の印を付けるかを決める。** 種類は、印の有無によらずこの表で決まる。印を `Translate` でなく `tx.Manager` が付けるのは、`Translate` に渡るエラーだけでは、送った後かが分からないからである。`pgconn.SafeToRetry` は、送った後の切断でも `true` を返すことがあるので、使わない。表で種類が決まる同じ原因には、文の実行時もコミット時も同じ種類を使う。コミット時の遅延制約の違反は、リポジトリの `Constraints` による翻訳を通らず、種類を付けずに返す。

| 事象 | 種類 |
|---|---|
| 直列化の失敗（40001）、デッドロック（40P01）、ロックを取れない（55P03） | 同時更新で競合した |
| 接続の例外と切断（08000、08006、08001、08003）、サーバーの停止（57P01、57P02、57P03、57P05）、SQLSTATE の無い切断（`io.ErrUnexpectedEOF`、`*net.OpError`、閉じたプール、`pgconn.ErrConnClosed`）、呼び出し側の ctx が生きているときの、SQLSTATE も期限切れも無い接続の確立の失敗、資源の不足（クラス53） | いまは利用できない |
| 呼び出し側の ctx が生きているときの pgx の期限切れ（`pgconn.Timeout`）。接続の確立の期限切れも含む | 時間切れ |
| トランザクションの結果が不明（08007、40003） | いまは利用できない。`COMMIT` への応答なら、`tx.Manager` が成否不明の印を付ける |
| DB の削除（57P04）、接続を拒まれた（08004）、DB が無い（3D000）、権限の不足（42501）、テーブルが無い（42P01）、認証の失敗（クラス28）、I/O とデータの破損（クラス58、XX） | 内部エラー |
| `Constraints` に載せた制約の違反（一意 23505、外部キー 23503、CHECK 23514） | 載せた具体エラー |
| `Constraints` に載っていない制約の違反と、その他のクラス23（NOT NULL の違反など）、プロトコルの違反（08P01）、データの例外（クラス22）、SQL の誤り（クラス42の残り）、読み取り専用トランザクションに対する書き込み（25006） | 種類を付けない。境界で「内部エラー」、`unclassified` になる（実装の間違い） |
| クエリのキャンセル（57014） | ctx が終了していればその理由に翻訳し、終了していなければ種類を付けずに返す |
| 行が無い（`pgx.ErrNoRows`） | 存在しない |

**サーバーが SQLSTATE で理由を答えたら、接続の確立の失敗でも、SQLSTATE の行で決める。** 認証の失敗（28P01）は、待っても直らないので「内部エラー」である。表に無い SQLSTATE には、種類を付けない。

`tx.ReadManager` の中で書き込むと、ロールの権限より先に `READ ONLY` が 25006 で拒む。42501 が出たら、読み取りに必要な権限の不足を調べる。

制約違反で返す結果は、その制約が保証する業務の決まりに従って決める。リポジトリは制約名と具体エラー（業務上の拒否、「すでに存在する」、「同時更新で競合した」など）の対応を `Constraints` に持つ。

対応する具体エラーが未決の制約違反は `Constraints` に載せず、種類を付けずに返す。同じ集約の同じ version を二重に追加したことを示す制約違反は、合意済みの競合時の結果に翻訳する。

## 業務の拒否に必要な制約

遅延制約の違反は、コミットで起きる。リポジトリの翻訳を通らないので、業務の拒否として返せず、「内部エラー」になる。**だから、業務の決まりは、書いた文がその場で拒まれる制約で守る。** 循環する外部キーなどで要る遅延制約の違反は、書いた人の誤りとして扱う。

## rdb.Translate

```go
// Constraints は、制約（一意、外部キー、CHECK）の名前から具体エラーへの対応である。例: "loan_item_id_on_loan_key" → item.ErrItemOnLoan。
type Constraints map[string]*errors.Error

func Translate(ctx context.Context, err error, constraints Constraints) error

var sqlStatePattern = regexp.MustCompile(`^[0-9A-Z]{5}$`)

func SQLState(err error) string {
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok && pgErr != nil && sqlStatePattern.MatchString(pgErr.Code) {
		return pgErr.SQLState()
	}
	return ""
}
```

変更が影響する境界で、翻訳表にないエラーの扱いを確かめる。
