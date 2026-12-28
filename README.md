# harness-pluginsv2

ハーネス全体が作り手に渡す体験は[コンセプト](コンセプト.md)にある。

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

plugin の配布物は `plugins/<plugin名>/` に置く。複数の plugin が使う知識は `plugins/shared-knowledge/` で直し、[写す道具](shared/harness-tools/tools/sync-shared-knowledge.py)で各 plugin に入れる。plugin を加えるときは、[配布契約](.agents/rules/plugin-package-contract.md) に従って両 manifest と公開入口を置き、[Claude Code](.claude-plugin/marketplace.json) と [Codex](.agents/plugins/marketplace.json) の marketplace に登録する。

検査には Python 3.10 以上、Bash、Git、`jq`、`rg`、mikefarah の `yq` v4、Go 1.27 と `golangci-lint` v2.15.0 が必要である。Go の見本が使う依存を取得できる環境か、依存がそろったキャッシュを用意する。ローカルと CI は同じ検査入口を使う。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

形式の検査と動作のテストはこの入口で実行する。指示のレビューと作業成果の評価は、変更の種類に応じて [検証の規約](.agents/rules/deterministic-validation.md) に従い、条件ごとの根拠を残す。

## リリースの手順

対象 plugin に関係する題材で作業成果を評価し、配布に必要な条件の根拠を確認する。題材と評価の規約は、別の非公開の置き場が持つ。そのうえで `release.py` に plugin 名と新しい version を渡す。`--apply` を付けると、その plugin の version だけを両 marketplace と両 manifest で更新する。

```bash
repo=$(git rev-parse --show-toplevel)
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version 5.4.0
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version 5.4.0 --apply
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

対象の plugin を両 runtime に導入し、version と配布元を照合する。GitHub から導入する場合は、公開済みの version と一致する checkout から `install-plugins.sh --plugin <plugin名>` を実行する。

## plugin の関係

**何を作るか、どんな世界にするか、それを作るかから考えるなら、`product-core` の `playbook` から始める。** そこで決めたコンセプトは、業務、体験、技術設計で迷ったときに照らす。

**なぜこの業務があるかを掘るなら `discover-purpose`、業務の実態と効いている決まりをたどるなら `discover-business`、確定した答えを資料にするなら `formulate-*` を選ぶ。** 業務に決める入口は無い。業務の原則は業務を知る人に問い、そこから導ける細部は、その資料を定式化する入口が決める。設計や運用から「決まりと合わない一件」が届いたら、`examine-feedback` が疑って確かめる。**どんな体験にするか、どう作るかは、案を比べて選ぶ。** 体験は `explore-user-experience`、技術設計は `explore-technical-design` で案を同じ失敗に当てて形式検証しながら比べ、`grill` で決める人と絞ってから、`formulate-*` で書く。何が正しいかの定義そのものは `business-core` が一周で持ち、`formulate-formal-verification` で何を形式検証するかを決め、`run-formal-verification` で反例を探すところまでが同じ配布物にある。設計が足した操作の壊れ方は、`technical-design` にある同じ名前の二つで確かめる。ユースケースはユーザー体験の側にあり、`business-core` は業務の目的・業務知識・業務連携・永続化の四つで閉じる。ほかの plugin の成果は、利用者が渡した場合に案件の資料と同じように判断の材料にできる。

**どの plugin も、それだけを導入して最後まで使える。** 配布物の本文は、ほかの plugin を前提にしない。組み合わせると何が良くなるか、無いときにどうするかは、各 plugin の README の「ほかの plugin と組み合わせる」にある。

電子チケット、経費精算、レンタルスペースの見本を、読みたい成果物から選べる。[コンセプトと何を作るか](plugins/product-core/internal/worked-examples/SKILL.md)、[業務の決まりと永続化](plugins/business-core/internal/worked-examples/SKILL.md)、[ユースケース・動線・画面](plugins/user-experience/internal/worked-examples/SKILL.md)、[技術設計と形式検証](plugins/technical-design/internal/worked-examples/SKILL.md)を参照する。

### 資料を書くときは、`write-doc` を一緒に使うと伝わりやすくなる

何を作るか、業務、ユーザー体験、技術設計、安全のどの資料でも、書くときと直すときに [`write-doc`](plugins/write-doc/README.md) を組み合わせられる。何を決めて書くかはそれぞれの plugin が、読み手に伝わる文章にすることは `write-doc` が受け持つ。

### 上流で確かめた要件を、設計と実装へ渡す

矢印は渡せる根拠と受け取り先の例を示す。点線の資料は利用者が選んで渡す。向かい合う二本の矢印は、根拠を渡した先から、食い違いの一件が返ることを示す。案件の問いに必要なつながりを選び、食い違いは判断を持つ資料へ戻す。要件を決めてから公開した後までの順序は[開発プロセスのあるべき姿](shared/docs/開発プロセスのあるべき姿.md)が持つ。[要件から実装と検証までの全体像](shared/docs/要件から実装と検証までの全体像.md)と[ハーネスプラグインの設計原則](shared/docs/ハーネスプラグインの設計原則.md)に、資料が持つ判断と照合の例がある。

```mermaid
flowchart TD
    P["product-core<br/>何を作るか、コンセプトと世界観、賭けるか"]
    A["依頼の断片"]
    subgraph BDD["business-core"]
        W["discover-purpose<br/>なぜこの業務があるかを掘る"]
        X["discover-business<br/>業務の実態を一件からたどる"]
        B["formulate-*<br/>業務の目的・業務知識<br/>業務連携・永続化"]
        V["formulate-formal-verification<br/>run-formal-verification<br/>形式検証で反例を探す"]
        EF["examine-feedback<br/>届いた一件を疑って確かめる"]
        W -->|理由と受益者| B
        X -->|実態と効いている決まり| B
        B -->|確かめる決まり| V
        V -->|不一致の一件| B
        EF -->|揺らいだ原則への答え| B
    end
    TD["technical-design<br/>機能ごとの作り方と戻し方<br/>機能をまたぐ約束と部品の分割<br/>クラウドの構成と費用<br/>設計の壊れ方の形式検証"]
    I["development-core<br/>実装、検証、変え続ける戦略<br/>整合性、テスト設計、本番復旧"]
    G["go-convention<br/>業務処理と保存・取得"]
    S["user-experience<br/>達成の観測、果たす方法、動線"]
    F["react-convention<br/>表示と操作"]
    SE["security-design<br/>許さない損失と入口の保護"]

    A -->|なぜやるのかの問い| W
    A -->|確かめたい問い| X
    A -->|確定した答えと根拠| B
    P -->|約束、一場面、外に置くもの、コンセプト| BDD
    P -->|思い描いた日常と、コンセプト| S
    P -->|コンセプトと、投じる上限| TD
    BDD & S & TD -.->|コンセプトか、賭ける理由を崩した一件| P
    B -->|業務知識・判定規則・確定済みの事実| S
    B -->|業務領域の境界| TD
    S -->|利用者が待てる長さと、答えの鮮度| TD
    S -->|動線と、画面のワイヤーフレーム| F
    B -->|業務知識と永続化| G
    TD -->|部品の分割と、<br/>約束を満たす仕組みと戻し方| I
    I -->|決まりの置き場と、作る場面| G
    I -->|API のスキーマと、作る場面| F
    B -->|業務知識と永続化| I
    G & F -->|実装とテストの証拠| I
    I -->|決まりと食い違う一件と根拠| BDD
    B -->|業務の問題と目的の番号と一文| SE
    SE -->|成立する経路と塞ぐ順| I
```

### 原理は残し、やり方は乗り換える

**長く残るのは原理で、道具や書き方は、いまその原理を満たすために選んだ手段である。** だから推奨には、それが無いと何がなぜ起きるかを先に書く。理由が分かれば、別の手段に替えても同じ問題を防げるかを判断でき、よりよい手段が出たら乗り換えられる。

たとえば lint の原理は、規約違反を、レビュー前に毎回同じ基準で検出することである。ESLint でも Oxlint でも、この原理は変わらない。ESLint から Oxlint に替えて同じ違反をより速く検出できるなら、移行を検討する。検出できなくなる違反があれば、別の検査で補うか、移行を見送る。

| 判断の条件 | 対応 |
|---|---|
| 今の方法で、原理が求める結果を得られない | 方法を変える |
| 原理が求める結果をよりよく得られる方法がある | 効果が移行の手間を上回る場合に替える。今まで防げた誤りを新しい方法でも防げるか、違反例で確かめる |
| ツールを替えても、原理が求める結果も、かかる時間や手間も変わらない | 今の方法を使う |
| 原理で説明できない事例がある | 例外を足す前に、原理がその事例にも成り立つかを確かめ、原理を見直す |

### 開発の三つの層を、どこで分けるか

| 層 | 答える問い | 示す内容 | ログ（Go） | 画面のテスト（React） | 違反の検出（Terraform） |
|---|---|---|---|---|---|
| `development-core` | 言語を問わず何を満たすか | [実装](plugins/development-core/skills/implementation-strategy/SKILL.md)、[検証](plugins/development-core/skills/verification-strategy/SKILL.md)、[変え続ける戦略](plugins/development-core/skills/change-strategy/SKILL.md) | 一件を調べると誰の対応が変わるかで、記録する出来事を選ぶ | 利用者が観測できる結果を確かめる | 違反を検出できる最も早い段階で止める |
| `go-convention`、`react-convention`、`terraform-convention` | その言語やツールでどう実装するか | ツール、型、構成、lint の推奨 | interceptor が RPC の結果を `log/slog` の JSON 形式で記録する | ロールと名前で要素を探し、失敗の応答は HTTP の境界で差し替える | 変数の `validation`、モックを使うテスト、plan の JSON の検査を使い分ける |
| 導入先の repository | このプロジェクトでは何を採用するか | 採用した方法と理由。決定済みの方法に従う | 使う logger と項目名 | 使うテストツールと対応するブラウザ | 必須の設定と CI の構成 |

言語やツールを替えても同じ判断が成り立つなら、`development-core` に書く。特定のツールや型が前提なら、それを扱う plugin に書く。複数の plugin が同じ判断を使う場合は、`plugins/shared-knowledge/` に一つだけ置いて配布する。

### 配布物ごとに、受け持つ仕事を見る

**どの問いに、どの資料と入口で答えるかは [要件から実装と検証までの全体像](shared/docs/要件から実装と検証までの全体像.md) が持つ。** 入口ごとの入出力と保証は、各配布物の README が持つ。ここが持つのは、どんな配布物があるかだけである。

| 配布物 | 受け持つ仕事 |
|---|---|
| [`product-core`](plugins/product-core/README.md) | 何を作るかを本人と一緒に見つけ、コンセプトと世界観を定め、現実の人で確かめ、それに賭けるかを決める |
| [`business-core`](plugins/business-core/README.md) | 一つの業務責任の中で机上で答えが閉じるもの、すなわち何が正しいかの定義そのものを確定させ、反例を探す |
| [`user-experience`](plugins/user-experience/README.md) | 達成を確かめる観測、判断に使うこと、果たす方法と動線、画面を使うならワイヤーフレームを決め、実際に使う人に当てて止まる箇所を取る |
| [`technical-design`](plugins/technical-design/README.md) | 機能ごとに、何を約束し、どう作り、壊れたらどう戻すかを一枚に書き、機能をまたぐ約束、部品の分割、クラウドの構成と費用を全体の一枚に書く。頼る保証を予算内で得られるまで往復し、設計の壊れ方を形式検証する |
| [`security-design`](plugins/security-design/README.md) | 誰にどの損失をどこまで許さないかを決め、被害に至る経路と強制点を設計し、今の実装で成立する経路を判定する |
| [`development-core`](plugins/development-core/README.md) | 決まった仕様を実装し、本番でも要件を満たせるようにする。業務ルールを守る実装、複数の層での検証と復旧、単純さと正しさを保って次の形に移す方法を扱う。整合性とテストを設計し、API と DB のスキーマを定め、実装の修正と引き渡しを行う |
| [`go-convention`](plugins/go-convention/README.md) | Go で勧める書き方。層ごとの実装とテスト、横断の契約、実装パターンの選び方、ディレクトリ構成と lint の出発点 |
| [`react-convention`](plugins/react-convention/README.md) | React の表示と操作の実装・修正。機能ごとの構成、lint、テストと実行する時点の提案 |
| [`terraform-convention`](plugins/terraform-convention/README.md) | 決まったクラウド構成を Terraform のコードにし、要求した保証をどの設定が満たすかと、適用すると何が消えるかを示す。ディレクトリと `state` の構成、検査と実行する時点の提案 |
| [`explore-essence`](plugins/explore-essence/README.md) | 対象の本質を探究する。例外や個別の決まりを、同じ理由で説明できる捉え方にする。業務に限らず、単独で使う |
| [`grill`](plugins/grill/README.md) | 成果を変える未決を、利用者と一問ずつ詰める |
| [`work-while-away`](plugins/work-while-away/README.md) | 寝ている間など、質問できない時間の仕事を、合意したゴールと範囲の中で進め、戻った利用者が短い時間で決められる報告を返す |
| [`skill-authoring`](plugins/skill-authoring/README.md) | skill の作成・更新、記憶の棚卸し |
| [`write-doc`](plugins/write-doc/README.md) | 読み手に渡す文章の執筆と、読み手に読ませる添削 |
