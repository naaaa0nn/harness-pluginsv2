# go-convention

**開発コア（`development-core`）の思想を、Go で実践するための plugin である。業務の理解を Go で実装し、正しいかを検証し、理解が変わったらコードを変える。**

開発コアは、何を、なぜそうするかを言語によらずに決める。この plugin は、それを Go でどう書き、どう確かめ、どう変えるかに答える。合意済みの業務ルールと設計に沿って、Go の業務処理、保存・取得、RPC などの入口を実装し、層ごとにテストする。エラー、ログ、トランザクションなどの共通規約も扱う。

この plugin だけでも使える。考え方を先に知りたい人は、[コンセプト](コンセプト.md)を読む。

## 開発コアの立場に、Go でどう答えるか

開発コアの実装・検証・変更の戦略について、立場ごとに Go での答えを並べる。CI には、Go 固有の検査と実行条件を渡す。[Go の検証コマンドと構成](skills/verify-in-go/references/verification-commands.md)で対象を決める。

### 実装する（実装の戦略）

| 立場 | Go ではどうするか | 読む所 |
|---|---|---|
| 1. 決まりを一文で言えるまでコードを書かない | 型を書く前に決まりを一文にし、その語を型とコマンドの名前に、断る理由を `Err<拒否の根拠>` の名前にする | [決まりを一文で言えるまで、型を書かない](skills/implement-in-go/references/model/types-and-judgement.md#決まりを一文で言えるまで型を書かない) |
| 2. 可否はドメインだけが判断し、業務上の区別は型で表す | 値は非公開フィールドの struct、状態は `//sumtype:decl` を付けた interface にする。可否はコマンドが `(Result, error)` で答え、usecase は状態を見て決めない | [可否はドメインだけが判断し、業務上の区別は型で表す](skills/implement-in-go/references/model/types-and-judgement.md#可否はドメインだけが判断し業務上の区別は型で表す)<br/>[ドメインモデル](skills/implement-in-go/references/model/domain-model.md) |
| 2 の続き：集約はコマンドに使い、最小の範囲にする | 集約を読むのは、集約を変える usecase（`command` と `orchestration`）だけにする。一覧は、集約を通さずに sqlc の行から表示用の型へ変換する | [クエリサービス](skills/implement-in-go/references/query/query-service.md) |
| 3. 集約に収まらない決まりは DB に守らせる | 可否はドメインが判断し、判断の前提がコミットまで変わらないことを DB が守る。制約の違反は、制約名の表で具体エラーに戻す。行をロックするなら、ロックする SQL と数える SQL を分ける | [同時に更新されても守る仕組みを選ぶ](internal/concurrency-control/SKILL.md)<br/>[リポジトリ](skills/implement-in-go/references/persistence/repository.md) |
| 4. 一緒に成り立つべき変更は一つのトランザクションでコミットする | usecase が `tx.Manager` の `Run` に関数で渡す。`BEGIN` と `COMMIT` はマネージャーだけが書く | [一緒に成り立つ変更は、一つの `Run` に置く](skills/implement-in-go/references/crosscutting/start-and-join-transactions.md#1-トランザクションの始まりと終わりは一つの部品だけが書く)<br/>[ユースケース](skills/implement-in-go/references/usecase/usecase.md) |
| 5. 分離レベルは `READ COMMITTED` を原則とする | `tx.Options` に毎回指定し、無ければ始めない。競合時のリトライはマネージャーだけが行う | [分離レベルは `ReadCommitted` を原則とし、毎回名指しする](skills/implement-in-go/references/crosscutting/start-and-join-transactions.md#2-忘れたら動くのでなく止まる) |
| 6. タイムアウトを失敗とみなさない | `errors.ErrOutcomeUnknown` の印を付けて返し、リトライしない。再送は、対象の ID かバージョンで断れなければ、冪等キーで見分ける | [タイムアウトを失敗とみなさず、成功、失敗、不明を分けて返す](skills/implement-in-go/references/crosscutting/start-and-join-transactions.md#コミットの成否とリトライを区別する)<br/>[冪等キー](skills/implement-in-go/references/crosscutting/idempotency.md) |
| 7. 守れない決まりは守れないと言う | 同時の操作で破れうる決まりは、検知と訂正の方法が決まるまで公開を止める。今の上限を超えた記録も復元できるようにし、上限はコマンドで拒む。型でも検査でも止まらない所は、報告に書く | [守れない決まりは、守れないと言う](internal/concurrency-control/SKILL.md#守れない決まりは守れないと言う) |
| 8. 見せてよいかと、操作を成立させてよいかを分ける | interceptor は入口を開く相手だけを表で決め、方針の無い RPC があれば起動しない。見せてよいかは Query が、成立させてよいかはコマンドが、引数の主体から決める | [見せてよいかと、操作を成立させてよいかを分ける](skills/implement-in-go/SKILL.md#見せてよいかと操作を成立させてよいかを分ける)<br/>[入口](skills/implement-in-go/references/entry/handler.md) |

### 検証する（検証の戦略）

| 立場 | Go ではどうするか | 読む所 |
|---|---|---|
| 1. 実装前に形式検証する条件 | Go に固有のことは無い。Go が受け取るのは、モデルが書き出したトレースである | [モデルのトレース](skills/verify-in-go/references/model-based-testing.md) |
| 2. モデルの期待値とコードを比べる | 保存したトレースの操作を `go test` で全件実行し、ドメインと、実物の DB を通したリポジトリで比べる。同時に動く操作では、実行の記録をモデルが説明できるかも調べる | [モデルのトレース](skills/verify-in-go/references/model-based-testing.md) |
| 3. PBT でモデルの範囲外を探す | rapid の `t.Repeat` で操作の列を生成し、不変条件を確かめる | [ステートフル PBT](skills/verify-in-go/references/stateful-pbt.md) |
| 3 の続き：外から届く入力をファジングで試す | 外の入力を最初に受け取る関数に標準の `testing.F` を使い、失敗した入力を `testdata/fuzz/` に残す | [ファジング](skills/verify-in-go/references/fuzzing.md) |
| 4. 失敗を再生して修正箇所を決める | rapid が縮めた操作列を残し、コードを直す前にモデルで再生する | [反例が見つかったとき](skills/verify-in-go/references/stateful-pbt.md) |
| 5. 期待値はコードを見る前に決める | 資料の BDD の ID と期待を、テーブル駆動のケース表に転記する | [ケース表](skills/verify-in-go/references/case-table.md) |
| 5 の続き：通すために検査を弱めない | `//nolint` には、対象の規則と理由を必ず書かせる（`nolintlint`）。弱めてよいかの承認には、Go に固有のことは無い | [ツール](skills/implement-in-go/references/code/tooling.md) |
| 6. 規約を型と lint で強制する条件 | 型、`golangci-lint`、同梱の `closedtypes`（漏れとゼロ値）と `layers`（境界づけられたコンテキスト、集約、層の境界）の順に選ぶ | [ツール](skills/implement-in-go/references/code/tooling.md)<br/>[型の漏れ](skills/implement-in-go/references/code/type-leaks.md)<br/>[検査を選んだ理由](skills/implement-in-go/assets/examples/docs/静的検査.md) |
| 7. 層ごとに検出する違反を決める | 判定は `domain`、SQL と制約は `repository`、コミットの範囲は `usecase`、認可と応答は `NewMux` を通す `handler` のテストで見る。利用者の目的を通す E2E には、Go に固有のことは無い | [ディレクトリごとのテスト](skills/verify-in-go/references/where-to-test.md) |
| 8. 自分の DB は、本物で確かめる | dockertest で本番と同じ製品と tag の PostgreSQL を起動し、コミットまで通す。同時に走るテストごとに DB を分け、並列に流す | [テスト用の DB](skills/verify-in-go/references/database-tests.md) |
| 9. 赤を見ていないテストは、数えない | 実装前の赤は `go test` で、書いた後の赤は、変更した行に Gremlins をかけて見る | [検証する](skills/verify-in-go/SKILL.md) |
| 10. 取り消せない誤りは実行前に防ぐ | 外部への送信は `Run` の外に置き、送信対象の回収と送信済みの記録を別の `Run` にする。ほかは Go に固有のことは無い | [ユースケース](skills/implement-in-go/references/usecase/usecase.md) |
| 11. 成功に必要な変更でエラーを分類する | `errors.Define` で12種類から一つを選ぶ。途中の層は `%w` で包まず、そのまま返す | [エラー](skills/implement-in-go/references/failures/errors.md) |
| 12. ログは操作の結果を一度だけ記録する | `log/slog` の logger を、原則として結果を確定する境界の部品にだけ注入し、レベルは `failure.Of` の対応表から引く | [ログ](skills/implement-in-go/references/failures/logs.md) |

### 変え続ける（変え続ける戦略）

| 立場 | Go ではどうするか | 読む所 |
|---|---|---|
| 1. 足す前に、消せるものを探す | package の中で使われない非公開の識別子は `unused` が、どの `main` からも届かない関数は `deadcode` が挙げる。どちらも候補で、消してよい証拠ではない | [1 節](skills/change-in-go/SKILL.md#1-足す前に消せるものを探す) |
| 2. 使われないものは、作らない | interface は使う側が、呼ぶメソッドだけで定義する。要求されない公開関数と型を外す | [2 節](skills/change-in-go/SKILL.md#2-使われないものは作らない) |
| 3. 初めから知っていたら書く形に直す | 条件が増えて、`if` や `bool` の引数を足すと、同じ決まりを直す場所か違反を見逃す場所が増えるなら、業務の区別を型にし、その型のメソッドに答えさせる。どちらも増えないと示せる時だけ、足した形でよい | [3 節](skills/change-in-go/SKILL.md#3-初めから知っていたら書く形に直す) |
| 4. 理解が変わったら、型も名前もテストも全部変更する | 新しい決まりから取った期待で、今のコードのテストが落ちるのを見てから、型と名前を変える。直し忘れた所は、ビルド、`gochecksumtype`、`closedtypes` に挙げさせる。新旧の判定を並べ、変えたい場面だけが変わったかを確かめる | [4 節](skills/change-in-go/SKILL.md#4-型も名前もテストも全部変更する) |
| 5. 一斉に切り替えられないものは、段階を踏む | 新旧の形の差は `dto` と `marshaller` の変換で受け、ドメインの型は新しい理解だけを持つ。DB の値は読む側を先に広げ、公開した関数は `Deprecated:` を付けて残す | [5 節](skills/change-in-go/SKILL.md#5-一斉に替えられないものは段階を踏む) |
| 6. 古い形を残さない | 消した識別子を使う Go のコードはビルドが挙げる。DB の行、送信済みのイベント、配布済みのクライアントは挙がらないので、使われていないことを別に確かめる | [6 節](skills/change-in-go/SKILL.md#6-古い形を残さない) |

## 頼み方

一つの決まりを通しで頼むか、することを一つ選んで頼む。複数の層が必要でも、一つの実装単位から始められる。

| 頼みたいこと | 頼む言葉 | 動く skill |
|---|---|---|
| 一つの決まりを、型から DB、入口、検証、変更まで通す | 「この決まりを Go で通しで実装して」 | [`playbook`](skills/playbook/SKILL.md) |
| 実装する | 「この集約の状態遷移と拒否を Go で実装し、テストを書いて」<br/>「このリポジトリを実装し、保存した結果とロールバックを PostgreSQL で確かめて」<br/>「この一覧の取得と並びを実装して、返る行をテストして」<br/>「この RPC を実装し、本番と同じ組み立てを通して確かめて」<br/>「この外部エラーの種類と翻訳を定めて」 | [`implement-in-go`](skills/implement-in-go/SKILL.md) |
| 検証する | 「この Go のテストを書いて」<br/>「すでにある保存処理の結果とロールバックを PostgreSQL で確かめて」<br/>「このテストが、決まりを破った時に落ちるか確かめて」 | [`verify-in-go`](skills/verify-in-go/SKILL.md) |
| 変え続ける | 「この種類を一つ足して、直し忘れが無いか確かめて」 | [`change-in-go`](skills/change-in-go/SKILL.md) |

各層の実装では先にテストを書き、期待との食い違いを観測する。保存と取得の例では実物の PostgreSQL を使う。

### 動く見本

図書館の貸出を題材に、[問題設定](skills/implement-in-go/assets/examples/docs/lending/問題設定.md)、形式モデル（操作の順序は Quint、表の行の組み合わせは Alloy）、全層の実装、テスト、lint の設定を持つ Go プロジェクトを同梱する。一回の貸出はいまの状態を持ち、貸した、返したという出来事は別の行に残す。形式モデルが書き出した操作列の再生、ステートフル PBT、同時実行のテストも動く。同時実行のテストは、[SQL を送る直前で操作を止め、次に進める操作をテストが決める小さな部品](skills/verify-in-go/references/concurrency-tests.md#割り込みの順を決める部品)で、割り込みの順を固定するか、総当たりで試す。業務のコードは境界づけられたコンテキストごとに分け、境界を越える import は静的検査が止める。認証と認可の実装は、参考の一例である。

- [実装の読み方](skills/implement-in-go/assets/examples/docs/実装の読み方.md)：どこに何を置き、なぜそう分けたか。
- [静的検査](skills/implement-in-go/assets/examples/docs/静的検査.md)：何を機械に止めさせ、なぜその検査を選び、何は止まらないか。
- [テスト](skills/implement-in-go/assets/examples/docs/テスト.md)：どのテストが何を確かめ、わざと入れた誤りを見つけるか。

### 層ごとに、渡すものと返るもの

ドメインモデルやリポジトリなど、対象となるコードの層と、コードで確かめたい場面を指定して頼む。

| 層と共通の規約 | 実装の根拠 | 成果物 |
|---|---|---|
| [型・関数・名前・パッケージ](skills/implement-in-go/SKILL.md) | 対象の Go コード、業務上の語と設計の根拠 | 型・関数・インターフェース・名前・パッケージの規約を適用した Go コード |
| [反例の修正先と回帰テスト](skills/verify-in-go/references/handle-counterexamples.md) | 探索的テスト、本番、生成した操作列で観測した結果 | 決まり・モデル・実装のどこを直すかと、回帰テストに残す条件 |
| [トランザクション](skills/implement-in-go/references/crosscutting/start-and-join-transactions.md)、[時刻と ID](skills/implement-in-go/references/crosscutting/operation-time-and-id.md)、[PostgreSQL のエラー翻訳](skills/implement-in-go/references/failures/translate-postgresql-errors.md) | 対象コードや設計、複数の層が使う共通の機能 | トランザクション、DB 接続、時刻、ID 生成、エラーの翻訳などの契約と、その定義や使用箇所 |
| [エラー](skills/implement-in-go/references/failures/errors.md) | 拒否の根拠、外部エラー、呼び出しや応答の境界 | 具体的なエラーの定義と種類、外部エラーの翻訳、応答とログレベルの対応表、続行の扱い |
| [ログ](skills/implement-in-go/references/failures/logs.md) | 対象処理と境界、失敗の種類、記録すべき属性 | 記録レベル、境界で一度だけ記録する箇所、秘匿を考慮したログ実装 |
| [ドメインモデル](skills/implement-in-go/references/model/domain-model.md) | 業務知識、各決まりを担う層やコンポーネント、確定済みの保存契約（保存する値とコミット方法） | 集約または値オブジェクト一つの Go 実装とテスト。必要なリポジトリの interface・復元 |
| [リポジトリ](skills/implement-in-go/references/persistence/repository.md) | コマンドデータモデル（永続化の資料）、対象の保存単位。あれば DB のスキーマと技術設計の資料 | 保存・復元を担うリポジトリか、手順のリポジトリと、PostgreSQL を通すテスト |
| [クエリサービス](skills/implement-in-go/references/query/query-service.md) | API のスキーマ、画面のワイヤーフレームと利用者の一日の場面、業務知識、永続化と DB のスキーマ、クエリサービスの interface | 読み取り専用の接続を使うクエリサービスと、PostgreSQL で取得結果を照合するテスト |
| [ユースケース](skills/implement-in-go/references/usecase/usecase.md) | 対象の処理・クエリ、業務と永続化の設計、接続先の実装。設計で決まっていれば、非機能要件と業務制約を担う層やコンポーネント、呼び出しを禁じる依存先 | 集約を変える usecase、集約を使わない手順、query のいずれか一つの実装と、手順・コミット範囲のテスト |
| [要求の保護と変換](skills/implement-in-go/references/entry/handler.md)、[プロセスの組み立てと停止](skills/implement-in-go/references/entry/process-lifecycle.md) | API の仕様、呼び出す処理、依存の組み立てと保護の要件 | RPC・受信境界・ワーカーの巡回の実装と、RPC・受信・巡回の公開境界を通すテスト |
| [テスト](skills/verify-in-go/SKILL.md) | 対象の振る舞い、資料の具体例や不変条件、既存テスト。形式モデルのトレースがあれば使う | 公開 API で観測する Go テスト。必要に応じて実 DB、モデルベーステスト、ステートフル PBT を使う検査 |

実装者は資料、依頼、コード、スキーマから、業務を判断する層、コミット範囲、保存・取得・応答の内容を確認する。結果が変わる未決事項に限って実装を保留する。

## 誤りを止めるために引き受けること

Go はゼロ値の生成と `switch` の漏れを許し、`map` にないキーにも値を返す。interface は暗黙に満たされ、エラーも無視できる。どれも、業務の決まりをコードで表す時に邪魔になる。AI が速く書くコードでも誤りを止めるために、短く書ける手軽さを手放し、型・変換・検査を増やす。

| 立場 | そうしないと起きること | 引き受けること、捨てるもの |
|---|---|---|
| [あり得ない状態は、作れない](skills/implement-in-go/references/model/types-and-judgement.md#あり得ない状態は作れない) | 使う側の確認を一か所忘れるだけで、壊れた値が保存まで届く | 型と変換が増える |
| [すべての集約の状態にコマンドの結果を定義する](skills/implement-in-go/references/model/domain-model.md#2-すべての状態がすべてのコマンドに答える) | 状態や操作を足しても、結果を決め忘れた組み合わせが動く | 実行時に拒否理由を返す。操作の可否はコンパイルで制限しない |
| [業務の判断は一か所だけがし、呼ぶ側は状態を見て決めない](skills/implement-in-go/references/usecase/usecase.md#1-業務の可否を判断せずコマンドに答えさせる) | 決まりが usecase に漏れ、変えた時に片方だけが直る | handler や SQL で先に拒否できない |
| [判断は純粋にし、値を書き換えず次の値を返す](skills/implement-in-go/references/model/types-and-judgement.md#判断は純粋にし値を書き換えず次の値を返す) | 判断の前提が途中で変わり、期限の境界も試せない | コピーの費用と、時刻と ID を渡す手間 |
| [結果を捨てず、分からないことを断定しない](skills/implement-in-go/references/model/types-and-judgement.md#結果を捨てず分からないことを断定しない) | 保存していない操作を成功と返し、成立済みの操作をリトライする | いつも成功か失敗かで答えることを捨てる |
| [トランザクションの始まりと終わりは、一つの部品だけが書く](skills/implement-in-go/references/crosscutting/start-and-join-transactions.md#1-トランザクションの始まりと終わりは一つの部品だけが書く) | 後始末の漏れと二重の成立が、障害や高負荷の時に初めて現れる | 競合時に処理の関数が再実行されうる |
| [忘れたら、動くのでなく止まる](skills/implement-in-go/references/crosscutting/start-and-join-transactions.md#2-忘れたら動くのでなく止まる) | 選び忘れが、同時実行や障害の時に初めて現れる | 単純な処理でも分離レベルなどを明示する。設定や前提が欠けたまま動くことを許さない |
| [失敗の種類を一つ選べば、応答もログも決まる](skills/implement-in-go/references/failures/errors.md) | 同じ失敗が、入口によって違う応答とログになる | エラーの文から呼び出し経路を読めることと、handler で特定のエラーだけ応答を変えることを捨てる |
| [業務は、技術を知らない](skills/implement-in-go/references/code/package-layout.md) | 画面や保存の都合で、業務の決まりが変わる | package と interface が増える |
| [本物で確かめ、壊して落ちるのを見る](skills/verify-in-go/SKILL.md) | SQL、制約、ロックが誤っていても緑になる | テストが遅くなる |

**実装方法は推奨であり、採るか、替えるか、採らないかは導入先で決める。既存の規約を優先する。** 型の書き方、lint、ライブラリを替えるときは、実装者が同じ誤りを防げるか反例で確かめ、採用理由を導入先の設計資料か規約に残す。業務ルールを守り、誤りを隠さないという要件は、方法を替えても必要である。

実装例では Go 1.27 を使う。Connect v1 は通信方式の一例である。lint は[設定](skills/implement-in-go/references/code/tooling.md)、依存を足す条件は[ライブラリの選択](skills/implement-in-go/references/code/libraries.md)、集約や履歴を採用する条件は[採用する条件](skills/implement-in-go/references/model/patterns.md)、同時更新から守る仕組みは[選ぶ順](internal/concurrency-control/SKILL.md)にある。

## ほかの plugin と組み合わせる

組み合わせる場合は、次の成果物を受け渡す。

| 組み合わせる plugin | 受け取るもの、渡すもの | 良くなること | 無いとき |
|---|---|---|---|
| `business-core` | 受け取る：業務知識と永続化 | 型とテストの期待を、決まりから取れる | 決まりを、依頼、コード、利用者の答えから集める |
| `user-experience` | 受け取る：番号のある一日の場面（終わりまでの一日）と届くもの、画面のワイヤーフレーム | 取得する項目と順を、利用者の判断に合わせられる | 依頼で示された取得結果に合わせる |
| `technical-design` | 受け取る：要件と業務制約を満たす仕組み | コミットする範囲と再送の扱いを、設計と一致させられる | 今のコードの仕組みを調べて合わせる |
| `development-core` | 業務ルールを担う層、API と DB のスキーマ、実装する場面、既存のトレースを受け取る。実装とテストを渡す | 複数の層にまたがる機能を順に進め、形式モデルの期待結果を Go のテストで再生できる | 一つの層だけを頼める。トレースがなければ、[形式検証が要る決まりか](skills/verify-in-go/SKILL.md#検証の順序と次へ進む条件)を先に確かめる |
| `security-design` | 受け取る：値と操作が成り立つ条件、入口の保護 | 条件を満たす時だけ成り立つ値と操作、入口ごとの認可と上限を、漏れなく実装できる | 依頼と今のコードの保護に合わせる |
| `security-convention` | 渡す：Go 固有の検査で覆う範囲。受け取る：言語をまたぐ対象と Go 側で補う証拠 | 依存や配布物の検査に Go の証拠を使える | 検査を組み込む担当へ直接渡す |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例を harness-pluginsv2 の checkout で実行すると、そこから Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin go-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
