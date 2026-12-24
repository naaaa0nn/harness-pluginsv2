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

plugin の配布物は、関心に対応する分類の `plugins/<分類>/<plugin名>/` に置く。plugin を加えるときは、[配布契約](.agents/rules/plugin-package-contract.md) に従って両 manifest と公開入口を置き、[Claude Code](.claude-plugin/marketplace.json) と [Codex](.agents/plugins/marketplace.json) の marketplace に登録する。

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

### まず、何に照らせば分かるかで引く

**いま何が間違いうるかではなく、間違っていたとき何に照らせば分かるかで、分類を引く。** `plugins/` 直下の名前がそれで、新しい入口の置き場も、入口が一つも無い流れも、ここで決まる。

| 分類 | 守るもの | 答え合わせの相手 |
|---|---|---|
| `product` | 作る価値があるか | 顧客が実際に困っているか、選ぶか |
| `business` | 何が正しいかの定義そのもの | 業務を決める人の答え |
| `experience` | 何をすると何が起きるかが、利用者に分かること | 実際に使う人の操作と勘違い |
| `structure` | 分けてつないでも約束が守れること | 同時実行、部分障害、順序 |
| `implementation` | コードが決めたとおり動くこと | 実行結果と、本物の DB |
| `platform` | 実物が、置いた前提を満たすこと | 本物のクラウドの挙動、上限、課金 |
| `operation` | 破れたときに取り返せること | 本番で実際に起きたこと |
| `security` | 許さない損失を、相手の手で出させないこと | 最大化してくる相手の最善手 |
| `work` | — | 製品ではなく、この plugin 群と資料そのものが対象 |

`platform` と `operation` の答え合わせの相手は、どちらも動いている本番である。分かれるのは**手がかりの取り方**で、`platform` は問えば答える（同じ設定なら同じ答えが返り、事故の前に確かめられる）が、`operation` は起きてからしか答えない（わざと起こさない限り、答えが来ない）。

**すでにある事実・要求・合意を確かめるなら `discover`、少数の原則で一貫した答えを決めるなら `decide`、確定した答えを資料にするなら `write-*` を選ぶ。** いずれも `bdd-discovery-and-formulation` の入口で、問いに応じて使える。ほかの plugin の成果は、利用者が渡した場合に案件の資料と同じように判断の材料にできる。

### 上流で確かめた約束を、設計と実装へ渡す

矢印は渡せる根拠と受け取り先の例を示す。点線の資料は利用者が選んで渡す。両向きの矢印は、一つの対話で事実の確認と決定を行き来できることを示す。案件の問いに必要なつながりを選び、食い違いは判断を持つ資料へ戻す。約束を決めてから公開した後までの順序は[開発プロセスのあるべき姿](shared/docs/開発プロセスのあるべき姿.md)が持つ。[要件から実装と検証までの全体像](shared/docs/要件から実装と検証までの全体像.md)と[ハーネスプラグインの設計原則](shared/docs/ハーネスプラグインの設計原則.md)に、資料が持つ判断と照合の例がある。

```mermaid
flowchart TD
    P["product-planning<br/>課題と価値仮説"]
    R["service-objectives<br/>守る結果と水準"]
    CA["cloud-architecture<br/>クラウドの構成"]
    A["業務の目的や依頼の断片"]
    subgraph BDD["bdd-discovery-and-formulation"]
        X["discover<br/>すでにある答えを確かめる"]
        C["decide<br/>原則から答えを導く"]
        B["write-*<br/>業務知識・業務連携・ユースケース"]
        L["write-*<br/>永続化・クエリ"]
        X <-->|根拠と論点| C
    end
    D["domain-modeling<br/>責務と整合性の境界"]
    CB["cross-boundary-guarantees<br/>分け方とつなぎ方"]
    DB["rdb-design<br/>制約・インデックス・トランザクション"]
    V["test-design<br/>観測の持ち場とシナリオ"]
    I["development-convention<br/>実装の進め方と層の判断"]
    G["go-convention<br/>業務処理と保存・取得"]
    F["react-convention<br/>表示と操作"]
    E["verification<br/>仕様と対象版、検査の効き目"]
    O["recoverability<br/>気づく・止める・数える・戻す"]
    SE["security-design<br/>許さない損失と入口の保護"]

    A -->|確かめたい問い| X
    A -->|決めたい問い| C
    A -->|確定した答えと根拠| B
    A -->|確定した答えと根拠| L
    P -.->|価値仮説と対象利用者| R
    P -.->|利用者が渡す価値仮説| BDD
    R -.->|利用者が渡す要求資料| BDD
    B -->|業務知識と BDD| D
    D -->|一緒に整合させる範囲| CB
    CB -->|形が頼る性質| CA
    CB -->|守る手段の選択| DB
    CB -->|二つを同時に決める約束は要るか| BDD
    L -->|保存の保証と読み取り要求| DB
    B -->|業務の例と利用者が見る結果| V
    B -->|業務知識・利用者の場面| F
    D -->|ドメインモデル| G
    L -->|永続化・クエリ| G
    DB -->|物理設計| G
    V -->|受入条件と観測する場面| I
    I -->|実装パターンと進め方| G
    V -->|合意した API 契約を写したシナリオ| G
    V -->|利用者が見る結果のシナリオ| F
    B -->|合意した決まりと業務例| E
    L -->|仕様と保存の保証| E
    G -->|実装とテストの証拠| E
    F -->|実装とテストの証拠| E
    V -->|検証方針と期待結果| E
    E -->|決まりと食い違う一件と根拠| BDD
    CA -->|満たせない性質と、その根拠| R
    B -->|許さない損失の識別子と一文| SE
    SE -->|成立する経路と塞ぐ順| I
    G -->|動いているもの| O
    CA -->|実物の構成と設定| O
    O -->|どの流れの定義が足りなかったか| BDD
```

### 作りたい成果から公開入口を選ぶ

「渡せる関連資料」には、利用者が入口に渡せる資料の例を示す。案件ですでに確定した資料も使える。

| plugin | 受け持つ仕事と公開入口 | 主な入力 | 主な出力 | 渡せる関連資料 |
|---|---|---|---|---|
| [`product-planning`](plugins/product/product-planning/README.md) | 課題発見 `discover-hidden-problem`、目指す方向 `set-product-north-star`、戦略 `set-product-strategy` | 具体的な出来事、顧客理解、価値仮説、確定した North Star | 課題と価値仮説、North Star、戦略 | — |
| [`grill`](plugins/work/grill/README.md) | 成果を変える未決を利用者と一問ずつ詰める `grill` | 検討対象、既存資料、利用者の回答 | 確認した前提、決定、未決 | — |
| [`service-objectives`](plugins/business/service-objectives/README.md) | 守る結果と範囲 `discover-requirements`、許す損失と測れる水準 `define-non-functional-requirements` | 依頼と根拠資料、当事者の目的、利用規模、制約 | 受益者と守る結果、品質を守る条件と水準、優先順位、未決 | `product-planning` の価値仮説 |
| [`cloud-architecture`](plugins/platform/cloud-architecture/README.md) | 指定したクラウド内の構成 `design-cloud-architecture`、性質と設定の対応 `map-properties-to-settings` | 指定した AWS または Google Cloud、守る結果と水準、分け方とつなぎ方、運用・予算の制約 | 編集できる構成図、選定理由、障害時の振る舞い、費用見込み、見直し条件 | `service-objectives` の水準、`bdd-discovery-and-formulation` の業務用語 |
| [`bdd-discovery-and-formulation`](plugins/business/bdd-discovery-and-formulation/README.md) | 見つける `discover`、決める `decide`、書く `write-business-knowledge`・`write-business-collaboration`・`write-use-case`・`write-persistence`・`write-query-model` | 目的と問い。決定には合意した原則、執筆には確定した答えと根拠 | 根拠のある既存の答え、原則から導いた答えと持ち主への問い、業務知識・業務連携・ユースケース・永続化・クエリと BDD | 利用者が渡す既存資料、コード、運用記録、要求や品質資料 |
| [`domain-modeling`](plugins/structure/domain-modeling/README.md) | 業務判断の持ち主と境界の設計 `model-domain` | 業務の例と規則。あれば既存の論理・物理設計や実装 | ドメインモデル、境界を選ぶ根拠、残る保証と未決 | `bdd-discovery-and-formulation` の業務知識、照合時は `rdb-design` の物理設計 |
| [`cross-boundary-guarantees`](plugins/structure/cross-boundary-guarantees/README.md) | 走らせたときの分け方とつなぎ方 `design-runtime-boundaries` | 守る約束の識別子と一文、一緒に整合させる範囲、約束に関わる操作と量 | 確定・応答・動かす単位・データの置き場の決定、約束ごとの守る手段、捨てた案と理由、形が頼る性質 |
| [`rdb-design`](plugins/implementation/rdb-design/README.md) | RDB の物理設計 `design-rdb-physical` | 残す事実、復元と取得、禁止する結果、対象 DBMS と版 | 制約、インデックス、分離、再試行と保証の範囲 | `bdd-discovery-and-formulation` の保存・クエリの契約。あれば `domain-modeling` の設計、`cloud-architecture` の構成 |
| [`screen-design`](plugins/experience/screen-design/README.md) | 判断の材料 `map-user-decisions`、画面の骨組み `draft-screen-skeleton`、画面間の動線 `draft-ux-story`、呼ぶ側との約束 `define-api-contract` | 画面と利用者の目的、業務規則、公開契約。動線には既存の画面図や画像 | 状態ごとの画面図と資料、分岐を含む UX 資料 | `bdd-discovery-and-formulation` の業務規則、合意した公開契約 |
| [`security-design`](plugins/security/security-design/README.md) | 守る結果の決定 `decide-what-to-protect`、脅威・防御・検証の設計 `design-security`、入口の保護 `protect-entry-points`、今の実装の監査 `audit-security` | 業務上の約束、許容範囲、対象構成、運用体制、調べる版のコード・設定・差分 | 守る結果と許容損失の資料、被害に至る経路・強制点・検証計画、成立する経路と塞ぐ順 | 利用者が渡す要件、構成・設定、コード、既存の検証結果 |
| [`recoverability`](plugins/operation/recoverability/README.md) | 事故への備え `design-incident-response`、予行 `rehearse-recovery`、起きたことの振り返り `review-incident` | 守る結果と許せる損失の識別子と一文、対象の構成、実際に起きたことの記録 | 気づく・止める・数える・戻す手だて、一度走らせた証拠、どの流れの定義が足りなかったかの問い |
| [`test-design`](plugins/structure/test-design/README.md) | 製品と変更の方針 `design-verification-strategy`・`design-change-verification`、観測の持ち場 `design-property-placement`、API・E2E `design-api-test-scenarios`・`design-e2e-test-scenarios`、探索 `plan-exploratory-testing` | 守る結果、合意した公開契約、設計、既存の試験 | 検証方針、受入条件、観測の配分、シナリオ、探索計画 | 業務資料、設計資料、既存の試験結果 |
| [`verification`](plugins/structure/verification/README.md) | 仕様の照合 `verify-spec`、形式モデルと高速化 `verify-with-model`、対象版の受入 `verify-implementation`、既存の証拠の監査 `audit-evidence`、検査が走り効いているかの点検 `wire-checks-to-run` | 合意した約束と業務例、仕様・設計、対象版の検査と記録 | 決まりと食い違う一件・未決、モデルと反例、約束ごとの証拠と範囲、対象版の判定または検査の効き目 | 業務知識、永続化資料、対象版と実行条件 |
| [`development-convention`](plugins/implementation/development-convention/README.md) | 層の責務 `apply-layer-convention`、内側からの実装 `develop-inside-out`、公開面の絞り込み `apply-yagni`、根本修正 `fix-root-cause`、読みやすさ `write-readable-code`、資料が決めていなかった所 `list-undecided-points` | 確定した業務・設計資料、API の公開契約、既存コードとテスト、対象入口 | 実装とテスト、責務と境界の判断、入口の保護の宣言 | `bdd-discovery-and-formulation`、`domain-modeling`、`rdb-design`、`test-design` のシナリオ |
| [`go-convention`](plugins/implementation/go-convention/README.md) | Go 共通 `write-go-code`・`apply-crosscutting-contracts`・`handle-errors`・`write-logs`・`apply-go-test-convention`、層別実装 `develop-domain-model`・`develop-repository`・`develop-query-service`・`develop-usecase`・`develop-handler` | 業務知識、ドメインモデル、保存とクエリの設計、物理設計、公開契約 | Go の各層のコードとテスト、横断契約、エラー・ログの扱い | `bdd-discovery-and-formulation`、`domain-modeling`、`rdb-design`、`test-design`、`development-convention` |
| [`react-convention`](plugins/implementation/react-convention/README.md) | React の表示と操作を実装・修正 `develop-react-frontend` | 対象の画面と操作、既存の実行環境とコード、表示・操作に関わる約束 | React の実装、観測した結果と未決 | — |
| [`skill-authoring`](plugins/work/skill-authoring/README.md) | skill の作成・更新 `author-skill`、題材での効き目の比較 `evaluate-skill`、記憶の棚卸し `triage-agent-memory` | 繰り返す仕事と例、対象のリポジトリ規約、既存 skill や記憶 | 自己完結した skill、記憶の行き先と根拠 | 採用した棚卸しの提案や現場で判断が分かれた例 |
| [`write-doc`](plugins/work/write-doc/README.md) | 読み手に渡す文章の執筆・改訂 `write-doc` | 素材、読み手とその問い。指定があれば保存先や書式 | 説明資料・PR 本文・報告・返信文などの完成文 | `grill` の決定、案件の既存資料 |
