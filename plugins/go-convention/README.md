# go-convention

**合意済みの業務ルールと設計に沿って、Go の業務処理、保存・取得、外部から呼ぶ入口を実装し、層ごとにテストする plugin。エラー、ログ、トランザクションなど複数の層で共有する規約も扱う。**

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
| [`develop-handler`](skills/develop-handler/SKILL.md) | API の仕様、つなぐ処理、組み立てや保護の要件 | RPC・受信境界・ワーカーの巡回の実装と、RPC・受信・巡回の公開境界を通すテスト |

層ごとの入口は、テストの失敗を観測してから実装する。保存と取得の見本は実物の PostgreSQL を使う。

## この plugin の立ち位置

**Go のコンパイラが通してしまう誤りを、型、指定しないと動かない契約、lint、実物の DB を通すテストで止める。**

Go は、ゼロ値を誰でも作れ、`switch` の漏れを止めず、`map` に無いキーにも値を返す。interface は暗黙に満たされ、エラーは捨てても動く。書き手の注意では、AI が速く書くコードの見落としを止められない。引き受けるのは、型と変換と検査が増えることである。捨てるのは、短く書ける Go の手軽さである。

| 迷う場面 | 推奨 | 決め手と、替えるとき |
|---|---|---|
| `type LoanID string` か、struct か | [非公開フィールドの struct と `New*`](skills/write-go-code/SKILL.md#1-業務の値は一つでも-struct-で包む) | 文字列リテラルや型変換で、検証を飛ばせるから。業務の意味が無い局所変数は包まない |
| 状態を一つの struct で持つか、型を分けるか | [状態ごとの型と、封じた interface](skills/develop-domain-model/SKILL.md#2-状態ごとに型を分け完全な値だけを作る) | sum type が無い弱点は `closedtypes` と `gochecksumtype` で補う。操作の可否が状態で変わらなければ分けない |
| ポインタで更新するか、次の値を返すか | [値レシーバで次の値を返す](skills/write-go-code/SKILL.md#5-値を書き換えず次の値を返す) | 判断の前提が途中で変わらないから。コピーが遅いと計測した所だけ替える |
| `%w` で層ごとに文脈を足すか | [足さずに返す](skills/handle-errors/SKILL.md#2-途中の層で-w-を重ねない) | 応答は分類で決まり、経路の文は集計できないから。調べる値は属性で運ぶ |
| 途中の層でもログを出すか | [結果を確定した境界が一度だけ出す](skills/write-logs/SKILL.md) | 一件の失敗が何件にも見えるから |
| 分離レベルとトランザクションに既定を持たせるか | [毎回指定させ、無ければ止める](skills/apply-crosscutting-contracts/SKILL.md) | 選び忘れが、同時実行の時にしか現れないから |
| handler で応答を作り分けるか | [最も外の interceptor だけが翻訳する](skills/develop-handler/SKILL.md) | 同じ拒否が RPC ごとに別の Code になるから |
| 一覧にもリポジトリを使うか | [書き込めないロールの pool で別に読む](skills/develop-query-service/SKILL.md) | 画面の都合が集約へ入るから。保存した値をそのまま見せるだけなら分けない |
| リポジトリを mock にするか | [実物の PostgreSQL を通す](skills/apply-go-test-convention/SKILL.md) | mock は SQL、制約、ロックの誤りがあっても通るから |

**推奨であり、採るか、変えるか、採らないかは、導入先の repository が決める。** すでに決まった書き方があれば、それが優先する。替えるなら、今の書き方が止めている誤りを新しい書き方でも止められるかを反例で確かめ、理由を導入先に残す。業務の決まりを破らないことと、間違いを隠さないことは、書き方を変えても要る。

見本は Go 1.27 を使う。Connect v1 は通信方式の一例である。lint は[設定](skills/write-go-code/references/tooling.md)、依存を足す条件は[ライブラリの選択](skills/write-go-code/references/libraries.md)、集約、履歴、同時更新の仕組みを選ぶ条件は[実装パターン](internal/implementation-patterns/SKILL.md)にある。言語に依らない判断は `development-core` が扱う。

## 受け取るもの

どの層が業務を判断し、どの範囲で変更をコミットし、何を保存・取得して外部へ返すかを、Go の実装とテストに反映する。根拠は資料、依頼、コード、スキーマなどから確かめ、結果が変わる未決事項だけを保留する。

## ほかの plugin と組み合わせる

この plugin だけで、最後まで使える。次を組み合わせると、受け渡しが確かになる。

| 組み合わせる plugin | 受け取るもの、渡すもの | 良くなること | 無いとき |
|---|---|---|---|
| `business-core` | 受け取る：業務知識と永続化 | 型とテストの期待を、決まりから取れる | 決まりを、依頼、コード、利用者の答えから集める |
| `user-experience` | 受け取る：ユースケースとワイヤーフレーム | 取得する項目と順を、利用者の判断に合わせられる | 依頼で示された取得結果に合わせる |
| `technical-design` | 受け取る：要件と業務制約を満たす仕組み | 確定する範囲と再送の扱いを、設計と一致させられる | 今のコードの仕組みを調べて合わせる |
| `development-core` | 受け取る：決まりの置き場、API と DB のスキーマ、作る場面。渡す：実装とテスト | 複数の層にまたがる機能を、順に進められる | 一つの層だけを頼む |
| `security-design` | 受け取る：入口の保護 | 入口ごとの認可と上限を、漏れなく実装できる | 依頼と今のコードの保護に合わせる |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin go-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
