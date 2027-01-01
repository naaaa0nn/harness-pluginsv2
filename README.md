# harness-pluginsv2

> **AI の速さを、多く出すことに使わない。一つを深く捉え、少なく残すことに使う。**

Claude Code と Codex に入れて、何を作るかを決める所から、業務、体験、設計、コード、公開した後の本番までを AI と一緒に詰める plugin 集である。要望や不具合が来たとき、機能や例外を足す前に、足したくなった理由を掘る。

効果を示す数字は、まだ無い。なぜこう考えるのか、どんな仕事には向かないかは、[コンセプト](コンセプト.md)にある。

## どこから始めるか

まず一つだけ試すなら、[`explore-essence`](plugins/foundations/explore-essence/README.md) を[導入](#導入と更新)し、山かっこの中を書き換えて頼む。業務の資料もコードも要らない。

```text
本質を探究して。最近、〈要望〉、〈要望〉、〈要望〉が続けて来た。別々に見えるが、同じことではないか。
```

三つを同じ理由で説明できる捉え方と、それで要らなくなるもの、選択として残るものが返る。説明できなければ、次に何を確かめるかが返る。

困っていることが決まっているなら、次の表から選ぶ。

| いま困っていること | 使う plugin | 頼み方 |
|---|---|---|
| 何を作ればよいか、決められない | [`product-core`](plugins/product-development/product-core/README.md) | 「何を作るか一緒に考えて」 |
| 好評なのに、何かが違う | [`product-core`](plugins/product-development/product-core/README.md) | 「聞いたら好評だったが、信じてよいか」 |
| 仕様に「ただし」が増え続ける | [`business-core`](plugins/product-development/business-core/README.md) | 「業務コアを詰めて」 |
| 例外だらけの業務の、判断を分ける違いと理由を見つけたい | [`discover-principles`](plugins/product-development/business-core/skills/discover-principles/SKILL.md) | 「この業務の原理原則を見つけて」 |
| 新しい一件を、いまの原理原則で説明できるか確かめたい | [`examine-feedback`](plugins/product-development/business-core/skills/examine-feedback/SKILL.md) | 「この具体例を原理原則に照らして考えて」 |
| 使う人が、途中で止まる | [`user-experience`](plugins/product-development/user-experience/README.md) | 「この体験を詰めて」 |
| 案はあるが、壊れたときに何を失うか分からない | [`technical-design`](plugins/product-development/technical-design/README.md) | 「この設計の案を出して詰めて」 |
| テストは通ったが、出してよいか自信が無い | [`development-core`](plugins/product-development/development-core/README.md) | 「この変更を引き渡せるか見て」 |
| どの検査で止め、落ちた後どう直し、どう本番へ置くかを決めたい | [`ci-strategy`](plugins/product-development/development-core/skills/ci-strategy/SKILL.md) | 「CI の戦略を決めて」 |
| 本番で、いま被害が出ている | [`operations`](plugins/product-development/operations/README.md) | 「本番で被害が出ている」 |
| 約束が破れても、客から聞くまで分からない | [`operations`](plugins/product-development/operations/README.md) | 「本番で間違いに気づけるようにして」 |
| 許さない損失に至る経路や、一つ奪われた時の被害の範囲が分からない | [`security-design`](plugins/product-development/security-design/README.md) | 「この機能を脅威モデリングして」「この変更で守りが破れないか見て」 |
| セキュリティの困りごとから設定や道具を選び、導入したい | [`security-convention`](plugins/product-development/security-convention/README.md) | 「private でコード解析する選択肢を比べて」 |

頼むときは、対象と、最近あった場面を一つ添える。渡すものと返ってくるものは、各 plugin の README にある。

## plugin の一覧

何について判断するかで、二つに分けて置く。作るプロダクトについて決めるものは `plugins/product-development/`、考え方と仕事の進め方を支えるものは `plugins/foundations/` にある。

### 作るプロダクトについて決める：何が正しく、どう作るか

| plugin | 受け持つ仕事 |
|---|---|
| [`product-core`](plugins/product-development/product-core/README.md) | だれのどんな変化を起こすかを選び、起きたかを人の行動で確かめて、作るか、続けるか、やめるかを決める |
| [`business-core`](plugins/product-development/business-core/README.md) | 業務の決まりを反例で試し、決まりと、その理由を資料にする |
| [`user-experience`](plugins/product-development/user-experience/README.md) | 使う人の用事が終わるまでの一日を描き、画面を使わない案も比べて方法を選び、届くものを決めて、本人の行動で確かめる |
| [`technical-design`](plugins/product-development/technical-design/README.md) | 設計の案に同じ失敗を当て、だれが何を失うかを比べて、作り方、戻し方、クラウドの構成と費用を決める。Terraform を使うなら、決めた構成をコードにし、適用すると何が消えるかを示す |
| [`development-core`](plugins/product-development/development-core/README.md) | 決まった仕様を実装、検証し、不具合を直す。本番で検知・停止・訂正できるコードを作り、次の形に変更する。CI の停止条件、失敗対応、デプロイ経路を決める |

### 作るプロダクトについて決める：どの段にも横断して問う

どちらも、作り終えてから足す工程ではない。業務の決まりを決める時から、設計、コード、公開した後まで、同じ問いを掛ける。

| plugin | 受け持つ仕事 |
|---|---|
| [`security-design`](plugins/product-development/security-design/README.md) | アプリと本番へ届ける道で、許さない損失と侵害時の被害の上限を決めて測り、本番で前提が崩れたら守りを見直す |
| [`security-convention`](plugins/product-development/security-convention/README.md) | セキュリティの困りごとごとに GitHub の設定・道具・設計手法を比べ、条件に合う守りを選ぶ。構成の組み込み、点検、検査の自動化も行う。 |
| [`operations`](plugins/product-development/operations/README.md) | 本番で約束が破れたことに気づき、被害を止め、損を戻し、間違えた判断を決めた段へ返す |

### 作るプロダクトについて決める：言語での書き方

| plugin | 受け持つ仕事 |
|---|---|
| [`go-convention`](plugins/product-development/go-convention/README.md) | 業務の理解を Go で実装し、正しいかを検証し、理解が変わったらコードを変える。決まり一つを型から DB、入口、検証、変更まで通すか、層を一つだけ頼む |
| [`react-convention`](plugins/product-development/react-convention/README.md) | React の画面と操作を実装、修正し、操作の対象と結果を利用者が確かめられるようにする |

### 考え方と仕事の進め方を支える

| plugin | 受け持つ仕事 |
|---|---|
| [`explore-essence`](plugins/foundations/explore-essence/README.md) | 例外や個別の決まりを、同じ理由で説明できる捉え方を探す。業務、コード、規約、組織など、対象を問わない |
| [`grill`](plugins/foundations/grill/README.md) | 人が決めることだけを対話で確かめ、決定、根拠、残る未決を記録にする |
| [`work-while-away`](plugins/foundations/work-while-away/README.md) | 寝ている間など質問できない時間の仕事を、合意した範囲で進め、戻った人が短い時間で決められる報告を返す |
| [`write-doc`](plugins/foundations/write-doc/README.md) | 読み手に伝わる文章を書き、書いた経緯を知らない読み手に読ませて直す |
| [`skill-authoring`](plugins/foundations/skill-authoring/README.md) | 繰り返し頼む仕事を skill にし、エージェントの記憶を棚卸しする |

## 組み合わせると、何が強くなるか

**どの plugin も、それだけを導入して最後まで使える。** 組み合わせると、一つの理由が、業務、体験、設計、コードの判断をそろえる。そして、形にして初めて見つかった反例が、その判断を決めた所へ返る。

```mermaid
flowchart TB
    P["product-core<br/>起こしたい変化"]
    B["business-core<br/>何が正しいか、なぜか"]
    U["user-experience<br/>どうやり遂げるか"]
    T["technical-design<br/>壊れたとき何を失わないか"]
    D["development-core と言語の plugin<br/>コードとテスト"]
    P --> B
    B --> U
    B --> T
    U --> D
    T --> D
    U -.->|"使う人が止まった"| B
    T -.->|"どう作っても満たせない"| B
    D -.->|"どの決まりにも<br/>当てはまらない"| B
    B -.->|"これでは変化が起きない"| P
    classDef normal fill:#162436,stroke:#8ab6ec,color:#f2f2f2,stroke-width:2px
    class P,B,U,T,D normal
    linkStyle 0,1,2,3,4 stroke:#8ab6ec,stroke-width:2px
    linkStyle 5,6,7,8 stroke:#ff1f2a,stroke-width:2px
```

青い線は、決めた理由が渡る道である。赤い点線は、反例が返る道である。`security-design`、`security-convention`、`operations` は、どの箱にも横断して問うので、この図には置いていない。[全体のコンセプト](コンセプト.md#セキュリティと運用どの段にも同じ問いを掛ける)が、段ごとの問いを示す。図は業務へ返る場合を中心に描いた。待てる長さのように体験で決めたことは体験へ、作り方で決めたことは技術設計へ返す。

一つだけで使うと、ほかの所で決めたことは、依頼と人の答えから集めることになる。反例も、その plugin が見る範囲でしか見つからない。

反例は、ひとりでには返らない。plugin は返す場面と返す先を示し、使う人がそれを次の plugin に渡す。業務へ返すときは、`business-core` に「決まりを見直すべきか」と頼む。

| 知りたいこと | 読む資料 |
|---|---|
| 一つの反例が一周する例と、plugin ごとに渡すもの、受け取るもの、無いときの進め方 | 各 plugin の README の「ほかの plugin と組み合わせる」 |
| どの問いに、どの資料と skill で答えるか | [要件から実装と検証までの全体像](shared/docs/要件から実装と検証までの全体像.md) |
| 迷った判断を、業務、体験、技術設計のどこが持つか | [責務の分担](shared/docs/責務の分担.md) |
| 要件を決めてから公開した後までを、どの順で進めるか | [開発プロセスのあるべき姿](shared/docs/開発プロセスのあるべき姿.md) |

### 推奨と、導入先の決まり

コードの書き方は、二つの層に分かれる。`development-core` は、言語を問わず何を満たすかを示す。`go-convention` と `react-convention` は、その言語でどう書くかを勧める。Terraform の書き方は、`technical-design` が勧める。**何を採用するかは導入先のリポジトリが決め、決まっていることがあれば、そちらに従う。**

推奨には、それが無いと何がなぜ起きるかを添えてある。長く残るのはその理由で、道具や書き方は替えてよい。たとえば lint の理由は、規約違反を、レビューの前に毎回同じ基準で見つけることである。ESLint から Oxlint に替えても、この理由は変わらない。同じ違反をより速く見つけられるなら替え、見つけられなくなる違反があれば、別の検査で補うか、移行を見送る。

- **替える**：いまの方法では求める結果を得られないとき。または、もっとよく得られる方法があり、効果が移行の手間を上回るとき。いままで防げた誤りを新しい方法でも防げるかを、わざと違反させて確かめる。
- **替えない**：求める結果も、かかる手間も変わらないとき。
- **理由のほうを見直す**：その理由では説明できない場面が見つかったとき。例外を足すのは、その後である。

## 導入と更新

リポジトリ直下の `install-plugins.sh` は、両 marketplace にある宣言から導入する plugin と version を読む。`--local` で現在の checkout を配布元にする。GitHub を配布元にする場合は、`naaaa0nn/harness-pluginsv2` の公開と対象の version の反映が前提になる。

リポジトリ内で次のコマンドを実行する。`--plugin` を省略すると全件、`--runtime` を省略すると両 runtime が対象になる。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin operations
bash "$repo/install-plugins.sh" --local --runtime codex
```

Claude Code は `CLAUDE_CONFIG_DIR`、Codex は `CODEX_HOME` を使う。未設定時はそれぞれ利用者のホームディレクトリの `.claude-personal`、`.codex-personal` を使うので、別の場所の設定で動かしているなら、この環境変数で指定する。導入処理は、有効な version、配布元、導入先の中身を照合する。version が同じまま配布元の中身が変わっていると、Claude Code は導入済みの中身を入れ替えないので、該当する plugin を示して失敗する。Claude Code の対話セッションに反映するときは再起動する。

Codex は既定で、skill の名前だけをモデルに渡し、説明文を渡さない。説明文も使って選ばせたいときは、`codex features disable omit_skill_descriptions` で設定する。skill が多いと、説明文は短く切られる。

### 廃止した plugin を消す

marketplace から消えた plugin は、更新しても導入先に残り、その skill も使われ続ける。新しい plugin を導入した後に、次を実行する。`CLAUDE_CONFIG_DIR` と `CODEX_HOME` は、導入のときと同じ場所を指定する。導入していない plugin については失敗と出るが、残りの処理は続く。

```bash
for plugin in bdd-discovery-and-formulation development-convention domain-modeling formal-verification \
  product-planning rdb-design screen-design system-design terraform-convention test-design verification \
  verification-strategy; do
  claude plugin uninstall "$plugin@harness-plugins" --scope user
  codex plugin remove "$plugin@harness-plugins"
done
```

## 開発

plugin の配布物は、[判断の対象](.agents/rules/plugin-package-contract.md#配布ディレクトリは何について判断するかで二つに分けて置く)に合わせて `plugins/product-development/<plugin名>/` か `plugins/foundations/<plugin名>/` に置く。複数の plugin が使う知識は `plugins/shared-knowledge/` で直し、[コピーする道具](shared/harness-tools/tools/sync-shared-knowledge.py)で各 plugin に入れる。plugin を加えるときは、[配布契約](.agents/rules/plugin-package-contract.md) に従って両 manifest と公開入口を置き、[Claude Code](.claude-plugin/marketplace.json) と [Codex](.agents/plugins/marketplace.json) の marketplace に登録する。

検査には Python 3.10 以上、Bash、Git、`jq`、`rg`、mikefarah の `yq` v4、Go 1.27 と `golangci-lint` v2.15.0 が必要である。Go の見本が使う依存を取得できる環境か、依存がそろったキャッシュを用意する。ローカルと CI は同じ検査入口を使う。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

形式の検査と動作のテストはこの入口で実行する。指示のレビューと作業成果の評価は、変更の種類に応じて [検証の規約](.agents/rules/deterministic-validation.md) に従い、条件ごとの根拠を残す。

## リリースの手順

対象 plugin に関係する題材で作業成果を評価し、配布に必要な条件の根拠を確認する。題材と評価の規約は、別の非公開の置き場が持つ。そのうえで `release.py` に plugin 名と、現在より大きい version を渡す。次の例の `<新しい version>` は、上げる先の version に書き換える。`--apply` を付けると、その plugin の version だけを両 marketplace と両 manifest で更新する。

```bash
repo=$(git rev-parse --show-toplevel)
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version "<新しい version>"
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version "<新しい version>" --apply
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

main に入れる前に、version の上げ忘れと、Claude Code の manifest の警告が無いことを確かめる。上げ忘れの検査は、手元の `origin/main` を基準に、中身が変わったのに version が同じ plugin を挙げる。

```bash
repo=$(git rev-parse --show-toplevel)
git -C "$repo" fetch origin main
python3 "$repo/shared/harness-tools/tools/check-version-bump.py" "$repo" --base origin/main
for manifest in "$repo"/plugins/*/*/.claude-plugin/plugin.json; do
  claude plugin validate --strict "${manifest%/.claude-plugin/plugin.json}" || echo "不合格: $manifest"
done
```

対象の plugin を両 runtime に導入し、version と配布元を照合する。GitHub から導入する場合は、公開済みの version と一致する checkout から `install-plugins.sh --plugin <plugin名>` を実行する。
