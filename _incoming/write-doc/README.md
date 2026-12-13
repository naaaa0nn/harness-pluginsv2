# write-doc

素材から、読み手が一つの判断か行動へ進める Markdown 資料と、編集できる図を書いて保存する package である。どの plugin の資料にも共通する書き方を、ここが一か所で持つ。

## 持っているもの

| 持っているもの | 置き場 | 答える問い |
|---|---|---|
| 書くときの規範 | [writing-norms.md](plugins/write-doc/skills/write-doc/references/writing-norms.md) | 文章をどう組み、何を削り、確かさをどう書き分けるか |
| 図解ガイド | [diagram-guide.md](plugins/write-doc/skills/write-doc/references/diagram-guide.md) | 図にするか表か文章か、どの図種を選び、何を欠かさず描くか |
| 標準12図種のサンプル | [diagram-samples/](plugins/write-doc/skills/write-doc/assets/diagram-samples/) | その図種を、どの記法と密度で描くか |
| 汎用の文書型 | [templates/](plugins/write-doc/skills/write-doc/assets/templates/) と [examples/](plugins/write-doc/skills/write-doc/assets/examples/) | ADR、概念説明、手順書、トラブルシューティング、README で何を外しやすいか |

図は、ER図、クラス図、ステートマシン図、シーケンス図、AWS 構成図、GCP 構成図、C4 構成図、DFD・信頼境界図、タイムライン図、スイムレーン付きフローチャート、ワイヤーフレーム・画面遷移図、2軸マトリクスの12種から、読み手の問いに合う一つを選ぶ。どれにも当たらない内容は、表か文章で書く。サンプルは draw.io で開いて編集できる `.drawio.svg` である。

業務知識、データモデル、要件、戦略のような領域ごとの文書型は、その領域の plugin が持つ。

## 使い方

公開入口は `write-doc` の一つである。素材と保存先を渡すと、資料を書いて保存し、保存した絶対パスと、仮に置いた前提、資料に「未決」と書いた点を報告する。文書型（`adr`、`concept`、`how-to`、`troubleshooting`、`readme`）は、指定したときだけ使う。

ほかの package は、上の表の規範、図解ガイド、サンプル、テンプレートを直接読んでよい。

図の書き出しと検品には、draw.io Desktop の CLI が要る。

## 構成

```text
plugins/write-doc/
├── .claude-plugin/plugin.json        二つの実行環境の manifest
├── .codex-plugin/plugin.json
└── skills/write-doc/                 公開入口
    ├── SKILL.md                      素材と資料の境目で外しやすい判断
    ├── references/
    │   ├── writing-norms.md          書くときの規範
    │   └── diagram-guide.md          図解ガイド
    └── assets/
        ├── diagram-samples/          標準12図種のサンプル（.drawio.svg）
        ├── templates/                汎用の文書型のテンプレート
        └── examples/                 型ごとの見本（判断が分かれる箇所の抜粋）
```

## 検査

```bash
bash /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/write-doc-plugins/scripts/validate.sh
bash /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/scripts/validate.sh /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/write-doc-plugins
```

`scripts/validate.sh` が判定するのは、package の構造、テンプレートと見本の組、図解ガイドとサンプルの対応、サンプルの書き出しの形、Markdown の相対リンクのように、意味が一意に決まることだけである。文章と図の出来は、読んで評価する。

保守の道具（構造の検査、release）は、隣に checkout した `../harness-tools/` のものを使い、この repository には写しを置かない。CI の `validate.yml` も `harness-tools` を隣に checkout して、`harness-tools/ci/validate.sh` を動かす。
