# go-convention

**合意済みの業務の決まりと設計から、Go の業務処理、保存・取得、外部の入口を、層ごとの実装とテストにする plugin。エラー、ログ、トランザクションなど複数の層で共有する規約も扱う。**

## どういう時に使うか

対象の層と、コードを通して確かめたい場面を指定して頼む。複数の層が必要なときも、依頼で選んだ一つの実装単位から進められる。

- 「この集約の状態遷移と拒否を Go で実装し、テストを書いて」なら `develop-domain-model`。
- 「保存した結果とロールバックを PostgreSQL で確かめて」なら `develop-repository`。
- 「この一覧の取得と並びを実装して、返る行をテストして」なら `develop-query-service`。
- 「この RPC を実装し、本番と同じ組み立てを通して確かめて」なら `develop-handler`。
- 「この外部エラーの分類と翻訳を定めて」なら `handle-errors`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`write-go-code`](skills/write-go-code/SKILL.md) | 対象の Go コード、業務上の語と設計の根拠 | 型・関数・インターフェース・名前・パッケージの規約を適用した Go コード |
| [`apply-crosscutting-contracts`](skills/apply-crosscutting-contracts/SKILL.md) | 対象コードや設計、複数の層が使う共通の機能 | トランザクション、DB 接続、時刻、ID 生成、エラー翻訳・分類表などの契約と、その定義や使用箇所 |
| [`handle-errors`](skills/handle-errors/SKILL.md) | 拒否の根拠、外部エラー、呼び出しや応答の境界 | 具体的なエラーの定義と分類、外部エラーの翻訳、応答や続行の扱い |
| [`write-logs`](skills/write-logs/SKILL.md) | 対象処理と境界、エラーの分類、記録すべき属性 | 記録レベル、境界で一度だけ記録する箇所、秘匿を考慮したログ実装 |
| [`apply-go-test-convention`](skills/apply-go-test-convention/SKILL.md) | 対象の Go の振る舞い、資料の具体例や不変条件、既存テスト | 公開 API で観測する Go テスト。必要に応じて実 DB や生成した操作列を使う検査 |
| [`develop-domain-model`](skills/develop-domain-model/SKILL.md) | 業務知識、採用した決まりの置き場、確定済みなら保存契約（永続化の資料が決めた、保存する値とコミット方法） | 集約または値オブジェクト一つの Go 実装とテスト。必要な永続化ポート・復元 |
| [`develop-repository`](skills/develop-repository/SKILL.md) | コマンドデータモデル（永続化の資料）、対象の保存単位。あれば DB のスキーマと技術設計の資料 | 保存・復元を担うリポジトリまたは手順のポートと、PostgreSQL を通すテスト |
| [`develop-query-service`](skills/develop-query-service/SKILL.md) | API のスキーマ、画面のワイヤーフレームとユースケース、業務知識、永続化と DB のスキーマ、クエリのポート | 読み取り専用の接続を使うクエリサービスと、PostgreSQL で取得結果を照合するテスト |
| [`develop-usecase`](skills/develop-usecase/SKILL.md) | 対象の処理・クエリ、業務・保存や取得の設計、接続する実装。設計が定めていれば、非機能要件と業務制約を満たす仕組みの持ち主と、呼んではいけない相手 | 変更の指示、処理の手順、クエリのいずれか一つの実装と、手順・確定範囲のテスト |
| [`develop-handler`](skills/develop-handler/SKILL.md) | API の約束、つなぐ処理、組み立てや保護の要件 | RPC・受信境界・ワーカーの巡回の実装と、RPC・受信・巡回の公開境界を通すテスト |

層ごとの入口は、対象の振る舞いを確かめるテストを先に置き、失敗を観測してから実装する。保存と取得では、実物の PostgreSQL で資料の前後の状態や取得結果を照合する。

## この plugin の立ち位置

**間違いを隠さず、業務の決まりを破らせないことは譲らない。そのための Go の書き方は勧める。どの形にするかを決めるのは、導入先の repository である。**

勧める形は、中立ではない。戦術的 DDD、CQRS、結果を見る古典派のテスト、値を書き換えない書き方に立っている。どれも、[選ぶときと選ばないとき](internal/implementation-patterns/SKILL.md)を添えてある。[ディレクトリ構成](skills/write-go-code/references/package-layout.md)、[lint と検査](skills/write-go-code/references/tooling.md)、テストの書き方も、勧める形である。

- **導入先にもう決まりがあれば、それに従う。** 勧める形と違うことだけを理由に、今あるコードを作り替えない。
- **決まっていなければ、勧める形から始める。** 決まったことは、導入先の資料と lint に残し、導入先の中で育てる。

## 考え方と、Go での提案の線引き

**左の列は、どの言語でも変わらない考え方である。この plugin が受け持つのは右の列で、「Go でやるなら、この実装でどうか」と、道具や型の形まで踏み込んで提案する。** 導入先が変えてよいのは右の列である。考え方だけが要るとき、ほかの言語で作るときは `implementation-core` を使う。

| 考え方 | Go での提案 |
|---|---|
| 失敗は、受け取った人が次にできることで分ける | 15 の分類を値で持ち、具体エラーは定義の時に一つを選ぶ。応答の Code もログレベルも、分類から表で引く。[`handle-errors`](skills/handle-errors/SKILL.md) |
| ログレベルは、運用する人に求める行動で決める。記録は一度だけ | `log/slog` の JSON を、interceptor など最も外の境界だけが出す。[`write-logs`](skills/write-logs/SKILL.md) |
| 結果と、残った状態で確かめる。DB は実物を使う | dockertest で本番と同じ tag の PostgreSQL を起動し、migration の履歴からスキーマを作る。[テストの共通規約](internal/test-conventions/SKILL.md) |
| 何をどの検証で確かめ、いつ実行するかを決める | Pull Request では静的検査、テスト、脆弱性、テストの見逃しを並列の job で、毎晩は試行回数を増やした PBT を実行する。[Go での検証の構成](internal/test-conventions/references/verification-commands.md) |
| 業務上の判定を純粋関数で書き、副作用を分離する | 値レシーバのコマンドが、次の状態と error を返す。時刻と ID は引数で渡し、`forbidigo` と `depguard` で直接の取得を止める。[`develop-domain-model`](skills/develop-domain-model/SKILL.md) |
| 変えてよいかの判断と、読む人への答えを分ける | `domain` と `query` の package を分け、`layers` が import を止める。[構成](skills/write-go-code/references/package-layout.md) |
| 判断の前提を、コミットまで守る | 分離レベルとリトライを `tx.Options` に必ず書かせる。[横断契約](internal/runtime-contracts/SKILL.md) |

例は Go 1.27、PostgreSQL と pgx/v5・sqlc、Connect-RPC v1、testify、gomock、dockertest、rapid で書いてある。違う道具を使う repository では、同じ結果を、その道具で満たす。

## 受け取るもの

業務判断の持ち主、確定範囲、保存と取得の保証、公開する結果は、ここでは決めず、Go の型、依存、トランザクション、テストに写す。表の「受け取るもの」は、資料になっていなくてもよい。依頼、コード、スキーマ、利用者の答えから分かれば進め、分からない結果に関わる部分だけを保留する。

## ほかの plugin と組み合わせる

この plugin だけで、最後まで使える。次を組み合わせると、受け渡しが確かになる。

| 組み合わせる plugin | 受け取るもの、渡すもの | 良くなること | 無いとき |
|---|---|---|---|
| `business-core` | 受け取る：業務知識と永続化 | 型とテストの期待を、決まりから取れる | 決まりを、依頼、コード、利用者の答えから集める |
| `user-experience` | 受け取る：ユースケースとワイヤーフレーム | 取得する項目と順を、利用者の判断に合わせられる | 依頼で示された取得結果に合わせる |
| `technical-design` | 受け取る：要件と業務制約を満たす仕組み | 確定する範囲と再送の扱いを、設計と一致させられる | 今のコードの仕組みを調べて合わせる |
| `implementation-core` | 受け取る：決まりの置き場、API と DB のスキーマ、作る場面。渡す：実装とテスト | 複数の層にまたがる機能を、順に進められる | 一つの層だけを頼む |
| `security-design` | 受け取る：入口の保護 | 入口ごとの認可と上限を、漏れなく実装できる | 依頼と今のコードの保護に合わせる |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin go-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
