> 共通の規約は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# AGENTS.md

このrepositoryは、技術文書の書き方の中核を持つ`write-doc` marketplaceのsourceである。持つものは三つで、書くときの規範、標準12図種の図解ガイドとそのサンプル、汎用の技術文書を書く入口である。

- marketplaceへ公開するインストール対象はpackage `write-doc`（`./plugins/write-doc`）だけにする。公開入口は`skills/write-doc` 1つで、内部skillは置かない。
- 文章の書き方は`references/writing-norms.md`、図の選び方と描き方は`references/diagram-guide.md`だけが持つ。同じ判断をSKILL.md、template、見本に書き写さない。
- 図種とサンプルは一対一にする。`references/diagram-guide.md`が挙げる図種ごとに、`assets/diagram-samples/<番号>-<名前>.drawio.svg`を1枚置く。サンプルはdraw.ioで編集できる`.drawio.svg`だけにし、生のSVG、Mermaid、中間の`.drawio`を置かない。
- 文書型は、どの領域の資料にも使える汎用の型だけを持ち、`assets/templates/<型>.md`と`assets/examples/<型>.example.md`の組で置く。特定の領域の型（業務知識、データモデル、要件、戦略など）は、その領域のpluginが持つ。
- templateは、外しやすい判断だけを冒頭のコメントに短く書き、本文段落で始める。メタ情報の一覧、引用block、節ごとの防御の注記、作業記録の欄を置かない。見本は、判断が分かれる箇所の抜粋にする。
- ほかのpackageが直接読んでよいのは、`references/writing-norms.md`、`references/diagram-guide.md`、`assets/diagram-samples/`、`assets/templates/`である。これらの置き場と名前を変えるときは、読む側のpluginと同時に変える。
- BDD、対話、収集、PR、product、agent作業方針をこのrepositoryへ同梱しない。
