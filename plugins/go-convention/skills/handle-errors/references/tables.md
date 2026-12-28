# 境界の表と翻訳表

## 応答の表

`rpcerr.Code` は分類から Connect の Code を引く。表の欠落時は[横断契約](../../apply-crosscutting-contracts/SKILL.md)に従う。

| 分類 | Connect の Code |
|---|---|
| 入力が不正 | InvalidArgument |
| 認証されていない | Unauthenticated |
| 許可されていない | PermissionDenied |
| 存在しない | NotFound |
| すでに存在する | AlreadyExists |
| 業務ルールに反する | FailedPrecondition |
| 利用上限に達した | ResourceExhausted |
| 未対応の操作 | Unimplemented |
| 中断された | Canceled |
| 同時更新で競合した | Aborted |
| 容量の上限を超えた | ResourceExhausted |
| 時間切れ | DeadlineExceeded |
| 依存先が利用できない | Unavailable |
| 回復不能 | Internal |
| 分類不能 | Internal |

## PostgreSQL の翻訳表

`rdb.Translate` が pgx のエラーを分類する表である。SQLSTATE のコードか、先頭二桁のクラスで分類する。

| 事象 | 分類 |
|---|---|
| 直列化の失敗（40001）、デッドロック（40P01）、ロックを取れない（55P03） | 同時更新で競合した |
| 接続の例外と切断（08000、08006、08001、08003）、サーバーの停止（57P01、57P02、57P03、57P05）、pgx の切断（`io.ErrUnexpectedEOF`、閉じたプール。pgx が `pgconn.ErrConnClosed` を提供する version ではそのエラーも対象）、呼び出し側の ctx が生きているときの接続の確立の失敗 | 依存先が利用できない |
| 資源の不足（クラス53） | 容量の上限を超えた |
| pgx の期限切れ（`pgconn.Timeout`） | 時間切れ |
| トランザクションの結果が不明（08007、40003）、DB の削除（57P04）、接続を拒まれた（08004）、DB が無い（3D000）、権限の不足（42501）、テーブルが無い（42P01）、認証の失敗（クラス28）、I/O とデータの破損（クラス58、XX） | 回復不能 |
| `Constraints` に載せた制約の違反（一意 23505、外部キー 23503、CHECK 23514） | 載せた具体エラー |
| `Constraints` に載っていない制約の違反と、その他のクラス23（NOT NULL の違反など）、プロトコルの違反（08P01）、データの例外（クラス22）、SQL の誤り（クラス42の残り）、読み取り専用トランザクションに対する書き込み（25006） | 分類不能（実装の間違い） |
| 問い合わせの取り消し（57014） | ctx が終わっていればその理由、終わっていなければ変えない |
| 行が無い（`pgx.ErrNoRows`） | 存在しない |

`tx.ReadManager` の中で書き込むと、ロールの権限より先に `READ ONLY` が 25006 で拒む。42501 が出たら、読み取りに必要な権限の不足と、SQL が `READ ONLY` を解除した可能性を調べる。

制約違反で返す結果は、その制約が保証する業務ルールに従って決める。リポジトリは制約名と具体エラー（業務上の拒否、「すでに存在する」、「同時更新で競合した」など）の対応を `Constraints` に持つ。

結果が未決の制約違反は `Constraints` に載せず、境界で分類不能として扱う。同じ集約の同じ version を二重に追加したことを示す制約違反は、合意済みの競合時の結果に翻訳する。
