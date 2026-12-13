# harness-pluginsv2

Claude Code と Codex で使うハーネスの plugin を、一つのリポジトリの marketplace から個別に導入・更新できる。

## 導入と更新

リポジトリ直下の `install-plugins.sh` は、両 marketplace にある宣言から導入する plugin と版を読む。`--local` で現在の checkout を配布元にする。GitHub を配布元にする場合は、`naaaa0nn/harness-pluginsv2` の公開と対象版の反映が前提になる。

リポジトリ内で次のコマンドを実行する。`--plugin` を省略すると全件、`--runtime` を省略すると両 runtime が対象になる。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin grill
bash "$repo/install-plugins.sh" --local --runtime codex
```

Claude Code は `CLAUDE_CONFIG_DIR`、Codex は `CODEX_HOME` を使う。未設定時はそれぞれ利用者のホームディレクトリの `.claude-personal`、`.codex-personal` を使う。導入処理は有効な版と配布元を照合する。Claude Code の対話セッションに反映するときは再起動する。

## 開発

plugin の配布物は `plugins/<plugin名>/` に置く。文章だけの plugin を加えるときは、[配布契約](.agents/rules/plugin-package-contract.md) に従って両 manifest と公開入口を置き、[Claude Code](.claude-plugin/marketplace.json) と [Codex](.agents/plugins/marketplace.json) の marketplace に登録する。

検査には Python 3.10 以上、Bash、Git、`jq`、`rg`、mikefarah 版 `yq` v4、Go 1.27 と `golangci-lint` v2.15.0 が必要である。Go の見本が使う依存を取得できる環境か、依存が揃ったキャッシュを用意する。ローカルと CI は同じ検査入口を使う。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

形式の検査と動作のテストはこの入口で実行する。指示のレビューと作業成果の評価は、変更の種類に応じて [検証の規約](.agents/rules/deterministic-validation.md) に従い、条件ごとの根拠を残す。

## リリースの手順

対象 plugin に関係する題材で [作業成果を評価](.agents/rules/evaluation-cases.md) し、配布に必要な条件の根拠を確認する。そのうえで `release.py` に plugin 名と新しい版を渡す。`--apply` を付けると、その plugin の版だけを両 marketplace と両 manifest で更新する。

```bash
repo=$(git rev-parse --show-toplevel)
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version 5.4.0
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version 5.4.0 --apply
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

対象の plugin を両 runtime に導入し、版と配布元を照合する。GitHub から導入する場合は、公開済みの版と一致する checkout から `install-plugins.sh --plugin <plugin名>` を実行する。

## plugin の関係

**すでにある事実・要求・合意を確かめるなら `discover`、少数の原則で一貫した答えを決めるなら `decide`、確定した答えを資料にするなら `write-*` を選ぶ。** いずれも `bdd-discovery-and-formulation` の入口で、問いに応じて使える。ほかの plugin の成果は、利用者が渡した場合に案件の資料と同じように判断の材料にできる。

### 上流で確かめた約束を、設計と実装へ渡す

矢印は渡せる根拠と受け取り先の例を示す。点線の資料は利用者が選んで渡す。両向きの矢印は、一つの対話で事実の確認と決定を行き来できることを示す。案件の問いに必要なつながりを選び、食い違いは判断を持つ資料へ戻す。[要件から実装と検証までの全体像](shared/docs/要件から実装と検証までの全体像.md)と[ハーネスプラグインの設計原則](shared/docs/ハーネスプラグインの設計原則.md)に、資料が持つ判断と照合の例がある。

```mermaid
flowchart TD
    P["product-planning<br/>課題と価値仮説"]
    R["system-design<br/>要件・非機能要件"]
    A["業務の目的や依頼の断片"]
    subgraph BDD["bdd-discovery-and-formulation"]
        X["discover<br/>すでにある答えを確かめる"]
        C["decide<br/>原則から答えを導く"]
        B["write-*<br/>業務知識・業務連携・ユースケース"]
        L["write-*<br/>永続化・照会"]
        X <-->|根拠と論点| C
    end
    D["domain-modeling<br/>責務と整合性の境界"]
    DB["rdb-design<br/>制約・索引・トランザクション"]
    V["verification-strategy<br/>公開契約・検証方針・シナリオ"]
    I["development-convention<br/>実装の進め方と層の判断"]
    G["go-convention<br/>業務処理と保存・取得"]
    F["react-convention<br/>表示と操作"]
    E["verification-strategy<br/>変更の検証"]

    A -->|確かめたい問い| X
    A -->|決めたい問い| C
    A -->|確定した答えと根拠| B
    A -->|確定した答えと根拠| L
    P -.->|価値仮説と対象利用者| R
    P -.->|利用者が渡す価値仮説| BDD
    R -.->|利用者が渡す要求資料| BDD
    B -->|業務知識と BDD| D
    L -->|保存の保証と読み取り要求| DB
    B -->|業務の例と利用者が見る結果| V
    B -->|業務知識・利用者の場面| F
    D -->|ドメインモデル| G
    L -->|永続化・照会| G
    DB -->|物理設計| G
    V -->|公開契約と受け入れの場面| I
    I -->|実装パターンと進め方| G
    V -->|API の公開契約| G
    V -->|公開契約とテスト方針| F
    G -->|実装とテストの証拠| E
    F -->|実装とテストの証拠| E
    V -->|検証方針と期待結果| E
```

### 作りたい成果から公開入口を選ぶ

「渡せる関連資料」には、利用者が入口に渡せる資料の例を示す。案件ですでに確定した資料も使える。

| plugin | 受け持つ仕事と公開入口 | 主な入力 | 主な出力 | 渡せる関連資料 |
|---|---|---|---|---|
| [`product-planning`](plugins/product-planning/README.md) | 課題発見 `discover-hidden-problem`、目指す方向 `set-product-north-star`、戦略 `set-product-strategy` | 具体的な出来事、顧客理解、価値仮説、確定した North Star | 課題と価値仮説、North Star、戦略 | — |
| [`grill`](plugins/grill/README.md) | 成果を変える未決を利用者と一問ずつ詰める `grill` | 検討対象、既存資料、利用者の回答 | 確認した前提、決定、未決 | — |
| [`system-design`](plugins/system-design/README.md) | 要件 `discover-requirements`、非機能要件 `define-non-functional-requirements`、クラウド構成 `design-cloud-architecture` | 依頼と根拠資料。構成設計には要件、論理設計、指定クラウド、運用・予算制約 | 要件、非機能要件、インフラ構成とその判断理由 | `product-planning` の価値仮説、`bdd-discovery-and-formulation` の業務用語や論理設計 |
| [`bdd-discovery-and-formulation`](plugins/bdd-discovery-and-formulation/README.md) | 見つける `discover`、決める `decide`、書く `write-business-knowledge`・`write-business-collaboration`・`write-use-case`・`write-persistence`・`write-query-model` | 目的と問い。決定には合意した原則、執筆には確定した答えと根拠 | 根拠のある既存の答え、原則から導いた答えと持ち主への問い、業務知識・業務連携・ユースケース・永続化・照会と BDD | 利用者が渡す既存資料、コード、運用記録、要求や品質資料 |
| [`domain-modeling`](plugins/domain-modeling/README.md) | 業務判断の持ち主と境界の設計 `model-domain` | 業務の例と規則。あれば既存の論理・物理設計や実装 | ドメインモデル、境界を選ぶ根拠、残る保証と未決 | `bdd-discovery-and-formulation` の業務知識、照合時は `rdb-design` の物理設計 |
| [`rdb-design`](plugins/rdb-design/README.md) | RDB の物理設計 `design-rdb-physical` | 残す事実、復元と取得、禁止する結果、対象 DBMS と版 | 制約、索引、分離、再試行と保証の範囲 | `bdd-discovery-and-formulation` の保存・照会の契約。あれば `domain-modeling`、`system-design` の設計 |
| [`formal-verification`](plugins/formal-verification/README.md) | 手法選択 `choose-formal-method`、モデルでの検証 `verify-with-alloy`・`verify-with-quint`、同じ検査の高速化 `speed-up-formal-verification` | 守る性質、業務規則、保存の保証、対象モデル | 手法の判断、モデルと例・反例、前提と探索範囲、同条件での計測 | `bdd-discovery-and-formulation` の業務知識・永続化 |
| [`screen-design`](plugins/screen-design/README.md) | 画面の骨組み `draft-screen-skeleton`、画面間の動線 `draft-ux-story` | 画面と利用者の目的、業務規則、公開契約。動線には既存の画面図や画像 | 状態ごとの画面図と資料、分岐を含む UX 資料 | `bdd-discovery-and-formulation` の業務規則、`verification-strategy` の公開契約 |
| [`security-design`](plugins/security-design/README.md) | 守るものの決定 `decide-what-to-protect`、層別分析 `analyze-browser-security`・`analyze-server-security`・`analyze-infrastructure-security` | 業務の結果、情報、システム構成。層別分析には守るものの資料 | 守る対象と信頼境界、層ごとの対策と残るリスク | `bdd-discovery-and-formulation` の業務知識、`system-design` の構成 |
| [`verification-strategy`](plugins/verification-strategy/README.md) | 戦略と変更方針 `design-verification-strategy`・`design-change-verification`、API・E2E `design-api-test-scenarios`・`design-e2e-test-scenarios`、持ち場 `design-property-placement`、探索 `plan-exploratory-testing`、照合 `verify-change` | 守る結果、設計とモデル、公開の振る舞い、変更差分、テスト・運用の証拠 | 検証戦略、公開契約とシナリオ、性質ごとの持ち場とテスト、探索計画、変更の判定根拠 | `bdd-discovery-and-formulation` の業務資料、設計・形式検証・実装で得た証拠 |
| [`development-convention`](plugins/development-convention/README.md) | 層の責務 `apply-layer-convention`、内側からの実装 `develop-inside-out`、公開面の絞り込み `apply-yagni`、根本修正 `fix-root-cause`、入口の保護 `protect-entry-points`、読みやすさ `write-readable-code` | 確定した業務・設計資料、API の公開契約、既存コードとテスト、対象入口 | 実装とテスト、責務と境界の判断、入口の保護の宣言 | `bdd-discovery-and-formulation`、`domain-modeling`、`rdb-design`、`verification-strategy` の資料 |
| [`go-convention`](plugins/go-convention/README.md) | Go 共通 `write-go-code`・`apply-crosscutting-contracts`・`handle-errors`・`write-logs`・`apply-go-test-convention`、層別実装 `develop-domain-model`・`develop-repository`・`develop-query-service`・`develop-usecase`・`develop-handler` | 業務知識、ドメインモデル、保存と照会の設計、物理設計、公開契約 | Go の各層のコードとテスト、横断契約、エラー・ログの扱い | `bdd-discovery-and-formulation`、`domain-modeling`、`rdb-design`、`verification-strategy`、`development-convention` |
| [`react-convention`](plugins/react-convention/README.md) | React の表示と操作をテスト先行で実装 `develop-react-frontend` | 業務知識、利用者の場面、照会、backend の公開契約、該当する入口の保護の宣言 | React の表示・操作とテスト | `bdd-discovery-and-formulation`、`verification-strategy`、`development-convention` |
| [`pull-request`](plugins/pull-request/README.md) | 競合解消 `resolve-pr-conflicts`、レビュー対応 `respond-to-pr-review` | 作業ブランチと差分、対象 PR、履歴、レビューコメント | 競合の説明または解消、指摘の採否と依頼範囲内の修正 | 案件の受入条件と検証手順 |
| [`collect-and-digest`](plugins/collect-and-digest/README.md) | 収集 `collect-notes`・`collect-sessions`・`collect-slack`、要約 `digest`・`make-session-digest` | 設定と対象期間、議事録・セッション・Slack、収集済みの素材 | 日付別の収集物、セッションの非公開索引、期間・セッションの要約 | 案件で用意した日付別の Markdown |
| [`skill-authoring`](plugins/skill-authoring/README.md) | skill の作成・更新 `author-skill`、記憶の棚卸し `triage-agent-memory` | 繰り返す仕事と例、対象のリポジトリ規約、既存 skill や記憶 | 自己完結した skill、記憶の行き先と根拠 | 採用した棚卸しの提案や現場で判断が分かれた例 |
| [`write-doc`](plugins/write-doc/README.md) | 資料の執筆 `write-doc` | 素材と保存先。指定された場合は文書型や追加の規範 | Markdown 資料と必要な図 | `collect-and-digest` の収集物、`grill` の決定、案件の既存資料 |
