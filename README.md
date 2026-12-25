# harness-pluginsv2

Claude Code と Codex で使うハーネスの plugin を、一つのリポジトリの marketplace から個別に導入・更新できる。

## 導入と更新

リポジトリ直下の `install-plugins.sh` は、両 marketplace にある宣言から導入する plugin と version を読む。`--local` で現在の checkout を配布元にする。GitHub を配布元にする場合は、`naaaa0nn/harness-pluginsv2` の公開と対象の version の反映が前提になる。

リポジトリ内で次のコマンドを実行する。`--plugin` を省略すると全件、`--runtime` を省略すると両 runtime が対象になる。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin grill
bash "$repo/install-plugins.sh" --local --runtime codex
```

Claude Code は `CLAUDE_CONFIG_DIR`、Codex は `CODEX_HOME` を使う。未設定時はそれぞれ利用者のホームディレクトリの `.claude-personal`、`.codex-personal` を使う。導入処理は有効な version と配布元を照合する。Claude Code の対話セッションに反映するときは再起動する。

## 開発

plugin の配布物は、関心に対応する分類の `plugins/<分類>/<plugin名>/` に置く。plugin を加えるときは、[配布契約](.agents/rules/plugin-package-contract.md) に従って両 manifest と公開入口を置き、[Claude Code](.claude-plugin/marketplace.json) と [Codex](.agents/plugins/marketplace.json) の marketplace に登録する。

検査には Python 3.10 以上、Bash、Git、`jq`、`rg`、mikefarah の `yq` v4、Go 1.27 と `golangci-lint` v2.15.0 が必要である。Go の見本が使う依存を取得できる環境か、依存が揃ったキャッシュを用意する。ローカルと CI は同じ検査入口を使う。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

形式の検査と動作のテストはこの入口で実行する。指示のレビューと作業成果の評価は、変更の種類に応じて [検証の規約](.agents/rules/deterministic-validation.md) に従い、条件ごとの根拠を残す。

## リリースの手順

対象 plugin に関係する題材で [作業成果を評価](.agents/rules/evaluation-cases.md) し、配布に必要な条件の根拠を確認する。そのうえで `release.py` に plugin 名と新しい version を渡す。`--apply` を付けると、その plugin の version だけを両 marketplace と両 manifest で更新する。

```bash
repo=$(git rev-parse --show-toplevel)
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version 5.4.0
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version 5.4.0 --apply
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

対象の plugin を両 runtime に導入し、version と配布元を照合する。GitHub から導入する場合は、公開済みの version と一致する checkout から `install-plugins.sh --plugin <plugin名>` を実行する。

## plugin の関係

### まず、何に照らせば分かるかで引く

**いま何が間違いうるかではなく、間違っていたとき何に照らせば分かるかで、分類を引く。** `plugins/` 直下の名前がそれで、新しい入口の置き場も、入口が一つも無い流れも、ここで決まる。

| 分類 | 守るもの | 答え合わせの相手 |
|---|---|---|
| `product` | 作る価値があるか | 顧客が実際に困っているか、選ぶか |
| `business` | 何が正しいかの定義そのもの | 業務を決める人の答え |
| `experience` | ユーザー体験。何をすると何が起きるかが、利用者に分かること | 実際に使う人の操作と勘違い |
| `structure` | どこまで許すかの水準と、分けてつないでも約束が守れること | 同時実行、部分障害、順序と、その水準が買えるか |
| `implementation` | コードが決めたとおり動くこと | 実行結果と、本物の DB |
| `platform` | 実物が、置いた前提を満たすこと | 本物のクラウドの挙動、上限、課金 |
| `operation` | 破れたときに取り返せること | 本番で実際に起きたこと |
| `security` | 許さない損失を、相手の手で出させないこと | 最大化してくる相手の最善手 |
| `work` | — | 製品ではなく、この plugin 群と資料そのものが対象 |

`platform` と `operation` の答え合わせの相手は、どちらも動いている本番である。分かれるのは**手がかりの取り方**で、`platform` は問えば答える（同じ設定なら同じ答えが返り、事故の前に確かめられる）が、`operation` は起きてからしか答えない（わざと起こさない限り、答えが来ない）。

**なぜこの業務があるかを掘るなら `discover-purpose`、業務の実態と効いている決まりをたどるなら `discover-business`、確定した答えを資料にするなら `formulate-*` を選ぶ。**決める入口は無い。** 新しい約束は、その資料を定式化する入口が、共通の判断原則に従って決めるか、結果を引き受ける人に返す。** 何が正しいかの定義そのものは `business-core` が一周で持ち、定式化した資料に `verify-spec` と `verify-with-model` で反例を探すところまでが同じ配布物にある。ユースケースとクエリはユーザー体験の側にあり、`business-core` は業務の目的・業務知識・業務連携・永続化の四つで閉じる。ほかの plugin の成果は、利用者が渡した場合に案件の資料と同じように判断の材料にできる。

### 上流で確かめた約束を、設計と実装へ渡す

矢印は渡せる根拠と受け取り先の例を示す。点線の資料は利用者が選んで渡す。向かい合う二本の矢印は、買えるかを確かめて水準へ戻すように、答えが出るまで往復することを示す。案件の問いに必要なつながりを選び、食い違いは判断を持つ資料へ戻す。約束を決めてから公開した後までの順序は[開発プロセスのあるべき姿](shared/docs/開発プロセスのあるべき姿.md)が持つ。[要件から実装と検証までの全体像](shared/docs/要件から実装と検証までの全体像.md)と[ハーネスプラグインの設計原則](shared/docs/ハーネスプラグインの設計原則.md)に、資料が持つ判断と照合の例がある。

```mermaid
flowchart TD
    P["product-planning<br/>課題と価値仮説、North Star、戦略"]
    CA["cloud-architecture<br/>クラウドの構成と費用"]
    A["依頼の断片"]
    subgraph BDD["business-core"]
        W["discover-purpose<br/>なぜこの業務があるかを掘る"]
        X["discover-business<br/>業務の実態を一件からたどる"]
        B["formulate-*<br/>業務の目的・業務知識<br/>業務連携・永続化"]
        V["verify-spec / verify-with-model<br/>仕様の照合と形式モデルの反例"]
        W -->|理由と受益者| B
        X -->|実態と効いている決まり| B
        B -->|確かめる約束| V
        V -->|不一致の一件| B
    end
    SA["software-architecture<br/>満たす水準、分け方、水準の負い手"]
    I["development-convention<br/>実装の進め方、層と集約の境界"]
    G["go-convention<br/>業務処理と保存・取得"]
    S["user-experience<br/>達成の観測、動線、画面、返す結果"]
    F["react-convention<br/>表示と操作"]
    E["verification<br/>観測の設計、仕様と対象の version、検査の効き目"]
    SE["security-design<br/>許さない損失と入口の保護"]

    A -->|なぜやるのかの問い| W
    A -->|確かめたい問い| X
    A -->|確定した答えと根拠| B
    P -.->|利用者が渡す価値仮説と対象利用者| BDD
    B -->|業務知識・判定規則・確定済みの事実| S
    B -->|業務の責任の分かれ方| SA
    S -->|利用者が待てる長さと、観測する結果| SA
    S -->|画面の骨組みと動線| F
    S -->|利用者が見る区画と操作| E
    B -->|永続化・クエリ| G
    SA -->|要求する保証と費用の見込み| CA
    CA -->|買えない保証と費用の上限| SA
    SA -->|守る範囲と水準の負い手| I
    E -->|受入条件と観測する場面| I
    I -->|実装パターンと進め方| G
    E -->|合意した API 契約を写したシナリオ| G
    E -->|利用者が見る結果のシナリオ| F
    B -->|合意した決まりと業務例| E
    G -->|実装とテストの証拠| E
    F -->|実装とテストの証拠| E
    E -->|決まりと食い違う一件と根拠| BDD
    B -->|許さない損失の識別子と一文| SE
    SE -->|成立する経路と塞ぐ順| I
```

### 配布物ごとに、受け持つ仕事を見る

**どの問いに、どの資料と入口で答えるかは [要件から実装と検証までの全体像](shared/docs/要件から実装と検証までの全体像.md) が持つ。** 入口ごとの入出力と約束は、各配布物の README が持つ。ここが持つのは、どの分類にどの配布物があるかだけである。

| 配布物 | 受け持つ仕事 |
|---|---|
| [`product-planning`](plugins/product/product-planning/README.md) | 現場の出来事から解く課題を見つけ、目指す未来と、そこへ近づく戦略を決める |
| [`business-core`](plugins/business/business-core/README.md) | 一つの業務責任の中で机上で答えが閉じるもの、すなわち何が正しいかの定義そのものを確定させ、反例を探す |
| [`user-experience`](plugins/experience/user-experience/README.md) | 達成を確かめる観測、動線、画面の骨組み、返す結果を決め、実際に使う人に当てて止まる箇所を取る |
| [`software-architecture`](plugins/structure/software-architecture/README.md) | どこまで許すかの水準を決め、どの単位に分けて何をどう渡すか、どの単位がどの水準を何で負うかを決める |
| [`verification`](plugins/structure/verification/README.md) | 違反をどこで観測するかを設計し、仕様・形式モデル・対象の version を約束に照らして判定する |
| [`cloud-architecture`](plugins/platform/cloud-architecture/README.md) | 指定したクラウドの中で、水準に適合する構成、障害時の振る舞い、費用見込みを決める |
| [`security-design`](plugins/security/security-design/README.md) | 誰にどの損失をどこまで許さないかを決め、被害に至る経路と強制点を設計し、今の実装で成立する経路を判定する |
| [`development-convention`](plugins/implementation/development-convention/README.md) | 責務の配置、実装の進め方、公開面の必要性、不具合の修正、可読性、入口の保護 |
| [`go-convention`](plugins/implementation/go-convention/README.md) | Go 1.27、PostgreSQL、Connect-RPC の構成で、層ごとの実装とテスト、横断の契約 |
| [`react-convention`](plugins/implementation/react-convention/README.md) | React の表示と操作の実装・修正 |
| [`grill`](plugins/work/grill/README.md) | 成果を変える未決を、利用者と一問ずつ詰める |
| [`skill-authoring`](plugins/work/skill-authoring/README.md) | skill の作成・更新、題材での効き目の比較、記憶の棚卸し |
| [`write-doc`](plugins/work/write-doc/README.md) | 読み手に渡す文章の執筆・改訂 |
