# go-convention

**合意済みの業務・設計資料から、Go の業務処理、保存・取得、外部の入口を、層ごとの実装とテストにする plugin です。エラー、ログ、トランザクションなど複数の層で共有する約束も扱います。**

## どういう時に使うか

対象の層と、コードを通して確かめたい場面を指定して頼みます。複数の層が必要なときも、依頼で選んだ一つの実装単位から進められます。

- 「この集約の状態遷移と拒否を Go で実装し、テストを書いて」なら `develop-domain-model`。
- 「保存した結果とロールバックを PostgreSQL で確かめて」なら `develop-repository`。
- 「照会モデルの一覧と順位を実装して、取得結果をテストして」なら `develop-query-service`。
- 「この RPC を実装し、本番と同じ組み立てを通して確かめて」なら `develop-handler`。
- 「この外部エラーの分類と翻訳を定めて」なら `handle-errors`。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「どの層に業務判断を置き、どの順に実装するか決めて」なら `development-convention`。
- 「利用者の操作と結果の表示を React で実装して」なら `react-convention`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`write-go-code`](skills/write-go-code/SKILL.md) | 対象の Go コード、業務上の語と設計の根拠 | 型・関数・インターフェース・名前・パッケージの規約を適用した Go コード |
| [`apply-crosscutting-contracts`](skills/apply-crosscutting-contracts/SKILL.md) | 対象コードや設計、複数の層が使う共通の機能 | トランザクション、DB 接続、時刻、ID 生成、エラー翻訳・分類表などの契約と、その定義や使用箇所 |
| [`handle-errors`](skills/handle-errors/SKILL.md) | 拒否の根拠、外部エラー、呼び出しや応答の境界 | 具体的なエラーの定義と分類、外部エラーの翻訳、応答や続行の扱い |
| [`write-logs`](skills/write-logs/SKILL.md) | 対象処理と境界、エラーの分類、記録すべき属性 | 記録レベル、境界で一度だけ記録する箇所、秘匿を考慮したログ実装 |
| [`apply-go-test-convention`](skills/apply-go-test-convention/SKILL.md) | 対象の Go の振る舞い、資料の具体例や不変条件、既存テスト | 公開 API で観測する Go テスト。必要に応じて実 DB や生成した操作列を使う検査 |
| [`develop-domain-model`](skills/develop-domain-model/SKILL.md) | 業務知識、ドメインモデル、確定済みなら保存契約 | 集約または値オブジェクト一つの Go 実装とテスト。必要な永続化の窓口・復元 |
| [`develop-repository`](skills/develop-repository/SKILL.md) | コマンドデータモデル、物理設計、対象の保存単位 | 保存・復元を担うリポジトリまたは手順の窓口と、PostgreSQL を通すテスト |
| [`develop-query-service`](skills/develop-query-service/SKILL.md) | クエリデータモデル、物理設計、照会の窓口 | 読み取り専用の接続を使うクエリサービスと、PostgreSQL で取得結果を照合するテスト |
| [`develop-usecase`](skills/develop-usecase/SKILL.md) | 対象の処理・照会、業務・保存や取得の設計、接続する実装 | 変更の指示、処理の手順、照会のいずれか一つの実装と、配線・確定範囲のテスト |
| [`develop-handler`](skills/develop-handler/SKILL.md) | 入口の公開契約、つなぐ処理、組み立てや保護の要件 | RPC・受信境界・ワーカーの巡回の実装と、本番の組み立てを通す API テスト |

層ごとの入口は、対象の振る舞いを確かめるテストを先に置き、失敗を観測してから実装します。保存と取得では、実物の PostgreSQL で資料の前後の状態や取得結果を照合します。

## 何をしないか

業務の決まりやモデルの境界の設計は、それぞれ `bdd-discovery-and-formulation` と `domain-modeling` が扱います。

データベースの保証を成立させる物理設計は `rdb-design`、言語をまたいだ実装順や層の責務は `development-convention` が扱います。

## ほかの plugin との関係

業務知識、ドメインモデル、保存と照会のモデル、物理設計、API の公開契約を、対象の層が必要とする範囲で受け取ります。

`verification-strategy` の公開契約は入口の実装に、`design-property-placement` が示す性質ごとの持ち場とテストは実装箇所と観測結果の確認に使えます。実装後はテスト結果を変更の検証へ渡せます。案件内の既存資料も入力にできます。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin go-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
