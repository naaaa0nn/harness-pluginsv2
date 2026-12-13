> 共通の規約は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# product-planning

この repository は、見えない課題の発見と、Product North Star と Product Strategy の立案と反証を扱う。インストール対象は package `product-planning`（`./plugins/product-planning`）だけで、公開入口は `skills/discover-hidden-problem`、`skills/set-product-north-star`、`skills/set-product-strategy` の三つである。内部 skill は置かず、各入口は自分の `SKILL.md`、`references/`、`assets/` だけで完結する。課題と価値仮説、Product North Star、Product Strategy の資料のテンプレートと見本は、それぞれを書く入口の `assets/templates/` と `assets/examples/` が持つ。

各入口は利用者に直接問わず、答えで結果が変わる論点を、論点、具体例か反例、選択肢、推奨と理由の未決として返して止まる。資料は各入口がテンプレートに従って自分で書き、保存する。ほかの plugin の名前、skill、template は本文に書かない。設定ファイルは置かず、保存先は依頼で受け取る。
