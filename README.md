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

**なぜこの業務があるかを掘るなら `discover-purpose`、すでにある事実・要求・合意を確かめるなら `discover-existing-answers`、少数の原則で一貫した答えを決めるなら `decide`、確定した答えを資料にするなら `formulate-*` を選ぶ。** 何が正しいかの定義そのものは `business-core` が一周で持ち、定式化した資料に `verify-spec` と `verify-with-model` で反例を探すところまでが同じ配布物にある。ユースケースとクエリは利用者の理解の側にあり、`business-core` は業務の目的・業務知識・業務連携・永続化の四つで閉じる。ほかの plugin の成果は、利用者が渡した場合に案件の資料と同じように判断の材料にできる。

### 上流で確かめた約束を、設計と実装へ渡す

矢印は渡せる根拠と受け取り先の例を示す。点線の資料は利用者が選んで渡す。両向きの矢印は、一つの対話で事実の確認と決定を行き来できることを示す。案件の問いに必要なつながりを選び、食い違いは判断を持つ資料へ戻す。約束を決めてから公開した後までの順序は[開発プロセスのあるべき姿](shared/docs/開発プロセスのあるべき姿.md)が持つ。[要件から実装と検証までの全体像](shared/docs/要件から実装と検証までの全体像.md)と[ハーネスプラグインの設計原則](shared/docs/ハーネスプラグインの設計原則.md)に、資料が持つ判断と照合の例がある。

```mermaid
flowchart TD
    P["product-planning<br/>課題と価値仮説"]
    R["service-objectives<br/>満たす結果と水準"]
    CA["cloud-architecture<br/>クラウドの構成"]
    A["依頼の断片"]
    subgraph BDD["business-core"]
        W["discover-purpose<br/>なぜこの業務があるかを掘る"]
        X["discover-existing-answers<br/>すでにある答えを確かめる"]
        C["decide<br/>原則から答えを導く"]
        B["formulate-*<br/>業務の目的・業務知識<br/>業務連携・永続化"]
        V["verify-spec / verify-with-model<br/>仕様の照合と形式モデルの反例"]
        W -->|理由と受益者| B
        X <-->|根拠と論点| C
        B -->|確かめる約束| V
        V -->|不一致の一件| B
    end
    I["development-convention<br/>実装の進め方、層と集約の境界"]
    G["go-convention<br/>業務処理と保存・取得"]
    S["screen-design<br/>画面の骨組みと動線"]
    F["react-convention<br/>表示と操作"]
    E["verification<br/>観測の設計、仕様と対象版、検査の効き目"]
    SE["security-design<br/>許さない損失と入口の保護"]

    A -->|なぜやるのかの問い| W
    A -->|確かめたい問い| X
    A -->|決めたい問い| C
    A -->|確定した答えと根拠| B
    P -.->|価値仮説と対象利用者| R
    P -.->|利用者が渡す価値仮説| BDD
    R -.->|利用者が渡す要求資料| BDD
    B -->|業務知識・達成の条件| S
    S -->|画面の骨組みと動線| F
    S -->|利用者が見る区画と操作| E
    B -->|永続化・クエリ| G
    E -->|受入条件と観測する場面| I
    I -->|実装パターンと進め方| G
    E -->|合意した API 契約を写したシナリオ| G
    E -->|利用者が見る結果のシナリオ| F
    B -->|合意した決まりと業務例、利用者が見る結果| E
    G -->|実装とテストの証拠| E
    F -->|実装とテストの証拠| E
    E -->|決まりと食い違う一件と根拠| BDD
    CA -->|満たせない性質と、その根拠| R
    B -->|許さない損失の識別子と一文| SE
    SE -->|成立する経路と塞ぐ順| I
```

### 作りたい成果から公開入口を選ぶ

「渡せる関連資料」には、利用者が入口に渡せる資料の例を示す。案件ですでに確定した資料も使える。

| plugin | 受け持つ仕事と公開入口 | 主な入力 | 主な出力 | 渡せる関連資料 |
|---|---|---|---|---|
| [`product-planning`](plugins/product/product-planning/README.md) | 課題発見 `discover-hidden-problem`、目指す方向 `set-product-north-star`、戦略 `set-product-strategy` | 具体的な出来事、顧客理解、価値仮説、確定した North Star | 課題と価値仮説、North Star、戦略 | — |
| [`grill`](plugins/work/grill/README.md) | 成果を変える未決を利用者と一問ずつ詰める `grill` | 検討対象、既存資料、利用者の回答 | 確認した前提、決定、未決 | — |
| [`service-objectives`](plugins/business/service-objectives/README.md) | 満たす結果と範囲 `discover-requirements`、許す損失と測れる水準 `define-non-functional-requirements` | 依頼と根拠資料、当事者の目的、利用規模、制約 | 受益者と満たす結果、品質を守る条件と水準、優先順位、未決 | `product-planning` の価値仮説 |
| [`cloud-architecture`](plugins/platform/cloud-architecture/README.md) | 指定したクラウド内の構成 `design-cloud-architecture` | 指定した AWS または Google Cloud、満たす結果と水準、分け方とつなぎ方、運用・予算の制約 | 編集できる構成図、選定理由、障害時の振る舞い、費用見込み、見直し条件 | `service-objectives` の水準、`business-core` の業務用語 |
| [`business-core`](plugins/business/business-core/README.md) | 一周を回す `settle-business-core`、掘る `discover-purpose`、見つける `discover-existing-answers`、決める `decide`、定式化する `formulate-business-purpose`・`formulate-business-knowledge`・`formulate-business-collaboration`・`formulate-use-case`・`formulate-persistence`・`formulate-query-model`、確かめる `verify-spec`・`verify-with-model` | 目的と問い。決定には合意した原則、執筆には確定した答えと根拠 | 根拠のある既存の答え、持ち主への問い、六つの資料と BDD、決まりと食い違う一件、形式モデルと反例 | 利用者が渡す既存資料、コード、運用記録、要求や品質資料 |
| [`security-design`](plugins/security/security-design/README.md) | 満たす結果の決定 `decide-what-to-protect`、脅威・防御・検証の設計と今の実装の監査 `design-security`、入口の保護 `protect-entry-points` | 業務上の約束、許容範囲、対象構成、運用体制、調べる版のコード・設定・差分 | 満たす結果と許容損失の資料、被害に至る経路・強制点・検証計画、成立する経路と塞ぐ順 | 利用者が渡す要件、構成・設定、コード、既存の検証結果 |
| [`verification`](plugins/structure/verification/README.md) | 観測の設計 `design-verification`、対象版の受入と検査の効き目 `verify-implementation` | 満たす結果と合意した約束・業務例、公開契約、対象版の検査と記録 | 観測の持ち場と実行時点、シナリオと探索計画、約束ごとの証拠と範囲、対象版の判定 | 業務知識、永続化資料、設計資料、対象版と実行条件 |
| [`go-convention`](plugins/implementation/go-convention/README.md) | Go 共通 `write-go-code`・`apply-crosscutting-contracts`・`handle-errors`・`write-logs`・`apply-go-test-convention`、層別実装 `develop-domain-model`・`develop-repository`・`develop-query-service`・`develop-usecase`・`develop-handler` | 業務知識、保存とクエリの設計、責務の置き場、公開契約 | Go の各層のコードとテスト、横断契約、エラー・ログの扱い | `business-core`、`verification`、`development-convention` |
| [`react-convention`](plugins/implementation/react-convention/README.md) | React の表示と操作を実装・修正 `develop-react-frontend` | 対象の画面と操作、既存の実行環境とコード、表示・操作に関わる約束 | React の実装、観測した結果と未決 | — |
| [`skill-authoring`](plugins/work/skill-authoring/README.md) | skill の作成・更新 `author-skill`、題材での効き目の比較 `evaluate-skill`、記憶の棚卸し `triage-agent-memory` | 繰り返す仕事と例、対象のリポジトリ規約、既存 skill や記憶 | 自己完結した skill、記憶の行き先と根拠 | 採用した棚卸しの提案や現場で判断が分かれた例 |
| [`write-doc`](plugins/work/write-doc/README.md) | 読み手に渡す文章の執筆・改訂 `write-doc` | 素材、読み手とその問い。指定があれば保存先や書式 | 説明資料・PR 本文・報告・返信文などの完成文 | `grill` の決定、案件の既存資料 |
