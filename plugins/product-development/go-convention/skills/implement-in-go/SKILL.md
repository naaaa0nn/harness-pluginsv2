---
name: implement-in-go
description: 業務の理解を、Go の型、DB、トランザクション、エラーで実装する。Go のコードを新しく書く仕事と、規約に合わせて直す仕事は、層も大きさも問わずここから始める。「この集約を Go で実装して」「保存したイベントから集約を復元して」「この値オブジェクトを書いて」「このリポジトリを実装して」「Outbox を回収するリポジトリを書いて」「この一覧の Query を書いて」「クエリサービスを実装して」「この usecase を書いて」「Outbox の回収と発行の手順を書いて」「この RPC を実装して」「interceptor を置いて」「main の組み立てを書いて」「Go のエラーを定義して」「この Go のエラーの種類を決めて」「DB のエラーを翻訳して」「一件の失敗で続けるか決めて」「Go でログを出して」「Go のどこでログを出すべきか」「Go のログレベルを決めて」「tx の張り方を知りたい」「横断的関心事の package を作って」「Translate の契約は」「この Go コードを規約に合わせて」「このシグネチャを直して」「この責務をどの package に置くか」「Go の lint を整えて」「この Go のライブラリを入れてよいか」と頼まれたときに使う。既にある型、列、API を変える仕事は change-in-go、テストだけの仕事は verify-in-go、一つの決まりを初めから通す仕事は playbook を使う。
---

# 業務の理解を Go で実装する

**間違った状態を、書けなくする。Go が止めないものは、書き手の注意でなく、型と契約と検査で補う。** Go のコンパイラは、ゼロ値、`nil`、分岐の漏れ、取り違えた `string`、捨てた結果を通す。

## いつも守ること

どの仕事でも、表の文は守る。リンク先は、その行の判断で迷った時に開く。先に読むのは、[頼まれた仕事の入口](#頼まれた仕事の入口)で当たった資料である。

| いつも守ること | 破ると起きること | Go で書く所と、書き忘れを止めるもの |
|---|---|---|
| [決まりを一文で言えるまで、型を書かない](references/model/types-and-judgement.md#決まりを一文で言えるまで型を書かない) | 書き手の推測が業務の答えになる | 一文に出てくる語を、型とメソッドの名前にする。止めるものは無く、書いた人が確かめる |
| [可否はドメインだけが判断し、業務上の区別は型で表す](references/model/types-and-judgement.md#可否はドメインだけが判断し業務上の区別は型で表す) | 不正な値が通り、入口ごとに判定が食い違う | `domain` の値オブジェクト、sum type、コマンド。コンパイラ、`gochecksumtype`、`closedtypes` が止める |
| [値オブジェクトには、その値に固有のメソッドだけを置く](references/model/domain-model.md#値オブジェクトにはその値に固有のメソッドだけを置く) | 業務の計算が、`String()` や `IsZero()` に埋もれる | `Value()` と業務の計算だけにする。`closedtypes` が止めるのは定番の名前だけなので、残りは書いた後に一つずつ読む |
| [業務は、技術を知らない](references/code/package-layout.md) | 保存や通信の都合で業務の決まりが変わる | import を外側から内側へだけ向ける。`layers` が止める |
| [判断の前提がコミットまで変わらないことは、DB に守らせる](../../internal/concurrency-control/SKILL.md) | 同時の操作が、どちらも正しく判定したまま決まりを破る | DB の制約か行ロックと、`repository` の `Constraints`。PostgreSQL が止める |
| [一緒に成り立つ変更は、一つの `Run` に置く](references/usecase/usecase.md#2-一緒に成り立つ変更は一度に取り消せないことはその外で行う) | クラッシュした時に、片方だけが残る | `usecase` の `tx.Manager.Run`。トランザクションの無い ctx を `rdb.ExecutorFromContext` が拒む |
| [分離レベルは `ReadCommitted` を原則とし、毎回名指しする](references/crosscutting/start-and-join-transactions.md#2-忘れたら動くのでなく止まる) | 選んだのか、忘れたのかを区別できない | `tx.Options` の名前付きの変数。指定が無ければ `tx.Manager` が始めない |
| [成功、失敗、不明を分けて返す](references/crosscutting/start-and-join-transactions.md#コミットの成否とリトライを区別する) | 成否不明を失敗と答え、再送で二重に成立する | 具体エラーの種類と、成否不明の印。`closedtypes` と、`failure.Of` の一つの対応表が止める |
| [守れない決まりは、守れないと言う](../../internal/concurrency-control/SKILL.md#守れない決まりは守れないと言う) | 引き受けるはずの人が知らないまま動く | 検知と訂正の方法が決まるまで公開を止め、報告に書く。機械で止めるものは無い |
| [見せてよいかと、成立させてよいかを分ける](#見せてよいかと操作を成立させてよいかを分ける) | 閲覧できる人を増やした日に、変更も通る | 見せる条件は Query、許す条件はコマンド、入口は方針の表。方針の無い RPC があれば起動しない |

表のうち、中心は「可否はドメインだけが判断し、業務上の区別は型で表す」と「成功、失敗、不明を分けて返す」である。後者は、トランザクションに限らず、どの戻り値にも当てはまる（[結果を捨てず、分からないことを断定しない](references/model/types-and-judgement.md#結果を捨てず分からないことを断定しない)）。書く前に導入先の規約を調べ、同じ誤りを防げるなら、そちらを優先する（[推奨の適用基準](../../internal/using-recommendations/SKILL.md)）。例は Go 1.27 で書いてある。

## 頼まれた仕事の入口

| 頼まれ方 | 読む資料 |
|---|---|
| 「この集約を Go で実装して」「この値オブジェクトを書いて」 | [型とメソッドの書き方](references/model/types-and-judgement.md)、[ドメインモデル](references/model/domain-model.md)。保存した出来事から復元するなら[イベントからの復元](references/model/restore-from-events.md)も読む |
| 「このリポジトリを実装して」「Outbox を回収するリポジトリを書いて」 | [リポジトリ](references/persistence/repository.md) |
| 「この一覧の Query を書いて」「クエリサービスを実装して」 | [クエリサービス](references/query/query-service.md) |
| 「この usecase を書いて」 | [usecase](references/usecase/usecase.md) |
| 「Outbox の回収と発行の手順を書いて」 | [Outbox の回収・送信・記録](references/usecase/outbox-delivery.md) |
| 「この RPC を実装して」「interceptor を置いて」、ワーカーの巡回と受信境界 | [要求の保護と変換](references/entry/handler.md) |
| 「main の組み立てを書いて」 | [プロセスの組み立てと停止](references/entry/process-lifecycle.md) |
| 「Go のエラーを定義して」「この Go のエラーの種類を決めて」 | [エラーの定義と扱い](references/failures/errors.md) |
| 「一件の失敗で続けるか決めて」 | [再処理と打ち切り](references/failures/resume-failed-operations.md) |
| 「Go でログを出して」「Go のどこでログを出すべきか」「Go のログレベルを決めて」 | [ログ](references/failures/logs.md) |
| 「tx の張り方を知りたい」 | [トランザクションの開始と参加](references/crosscutting/start-and-join-transactions.md) |
| 「横断的関心事の package を作って」 | `tx` は[マネージャー](references/crosscutting/transaction-manager.md)と[型の契約](references/crosscutting/start-and-join-transactions.md)、時計と ID は[操作の時刻と ID](references/crosscutting/operation-time-and-id.md)、置き場は[package 構成](references/code/package-layout.md) |
| 「DB のエラーを翻訳して」「Translate の契約は」 | [PostgreSQL のエラー翻訳](references/failures/translate-postgresql-errors.md) |
| 「再送で二重にならないようにして」 | [冪等キー](references/crosscutting/idempotency.md) |
| 「集約にする？」「CQRS は要る？」「イベントソーシングにする？」 | [採用する条件](references/model/patterns.md) |
| 「どの行をロックする？」「同時に来たら破れない？」 | [守る仕組みを選ぶ順](../../internal/concurrency-control/SKILL.md) |
| 「この責務をどの package に置くか」 | [package 構成](references/code/package-layout.md) |
| 「interface をどこに置く？」「このメソッドの名前と戻り値は？」 | [interface とメソッド](references/code/interfaces.md) |
| 「全部の層の見本を見たい」 | [問題設定](assets/examples/docs/lending/問題設定.md)と[実装の読み方](assets/examples/docs/実装の読み方.md)、[静的検査](assets/examples/docs/静的検査.md)、[テスト](assets/examples/docs/テスト.md)。`assets/examples` は、形式モデル、全層の実装とテスト、lint の設定を持つ、動く Go プロジェクトである。外部サービスへ送る手順は[断片](assets/snippets/overdue-notices.md)に置く |
| 「このシグネチャを直して」 | [型とメソッドの書き方](references/model/types-and-judgement.md)、[interface とメソッド](references/code/interfaces.md) |
| 「この Go コードを規約に合わせて」 | [型とメソッドの書き方](references/model/types-and-judgement.md)と、コードがある層の行 |
| 「Go の lint を整えて」 | [検査ツール](references/code/tooling.md)、[検査に任せるかの決め方と、試し方](assets/examples/docs/静的検査.md) |
| 「この Go のライブラリを入れてよいか」 | [ライブラリ](references/code/libraries.md) |
| 集約・値オブジェクト、保存の BDD、実 DB での取得、usecase、API のテスト | [層ごとのテスト](../verify-in-go/SKILL.md#どのディレクトリで何をテストするか) |
| mock、テストデータ、BDD の網羅など、層を問わないテスト | [Go で検証する](../verify-in-go/SKILL.md) |
| すでに記録や呼び手がある型、列、API を変える | [Go で変え続ける](../change-in-go/SKILL.md) |
| 一つの決まりを、型から入口、検証まで通す | [プレイブック](../playbook/SKILL.md) |

**どの層も、テストを先に書き、失敗を確かめてから実装し、同じテストを通す。** 一度に進めるのは、集約か値オブジェクト一つ、リポジトリかクエリサービス一つ、操作一つである。

## 見せてよいかと、操作を成立させてよいかを分ける

**情報を見せてよいかは Query（クエリサービスの実装）が、操作を成立させてよいかはドメインのコマンドが、別々に判断する。入口が決めるのは、だれの要求かと、その主体に入口の利用を許すかだけである。** 一方の答えからもう一方を推論しない。

Go では、handler が主体を一度取り出し、usecase を通して、Query とコマンドの引数に渡す。入口の方針は interceptor が Procedure ごとの表から引き、[方針の無い Procedure があれば起動に失敗させる](references/entry/handler.md#2-保護は忘れたら拒む)。コマンドの認可判定に使う事実は、usecase が変更と同じ `Run` の中で読む。リポジトリは、閲覧の権限で拒まない。

## 本物で確かめ、壊して落ちるのを見る

**自分が作ったものは差し替えずに試し、誤りを入れるとテストが落ちるところまで見る。** 引き受けるのは、テストの遅さである。Go では、実物の DB と変異テストを使う（[Go で検証する](../verify-in-go/SKILL.md)）。

書き終えたら、`go fix ./...` の差分を読み、[機械検査](../verify-in-go/SKILL.md#機械検査)を version を固定して通す。導入先に lint の設定が無いか、設定を変えるなら、先に[lint の設定](references/code/tooling.md)を読む。標準か既存の依存で同じ誤りを防げるなら、依存を足さない（[足す条件](references/code/libraries.md)）。今回足した型と公開関数のうち、依頼や決まりから要求されないものを外す。

**型でも検査でも止まらない所を、報告に書く。** 値に固有でないメソッド、`make([]T, n)` の空の要素、usecase の `if l.IsReturned()` は止まらない（[見つけられないもの](references/code/type-leaks.md)）。書いた後に自分で読み、レビューにも伝える。

## 止まるとき

次に当たれば、結果が変わる部分の実装だけを保留し、業務ルールや設計を決める人に確かめる。

- 資料に無い状態、行為、拒否、業務上の識別子が要る。決まりを各層に割り当てた設計が、業務の決まりと矛盾する。
- 判断に要る時刻を、時点の値で受け取れない。
- 合意の無いフォールバックか、例に無い外部依存が要る。理由と候補を依頼者に伝える。フォールバックなら、続行した場合に表に出なくなる失敗も伝える。
- 生成コードを直す必要がある。次の生成で手修正が消えるため、生成元の SQL や proto の変更を提案し、変更後は再生成する。生成物の差分は[機械検査](../verify-in-go/SKILL.md#機械検査)で確かめる。
- 名前しだいで、指す業務の概念か公開名が変わる。内部の綴りだけなら、業務の語から選んで進む。
