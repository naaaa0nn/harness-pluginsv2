> 共通の規約は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# AGENTS.md

このrepositoryは収集とdigestのmarketplaceである。marketplaceへ公開するインストール対象はpackage `collect-and-digest`（`./plugins/collect-and-digest`）だけにし、公開入口は `skills/` 直下の `collect-notes` / `collect-slack` / `collect-sessions` / `digest` / `make-session-digest` の5つとする。内部skillは置かない。各入口は自身の `SKILL.md`、`references/`、`scripts/`、`assets/` と、package共有code `lib/collection_store.py` だけで完結し、ほかの入口とは公開の入出力だけで受け渡す。

文書型 `period-digest` と `agent-session-digest` は、このrepositoryが持つ。形は `digest` と `make-session-digest` の `assets/templates/<型>.md` と `assets/examples/<型>.example.md` が決め、収集器に固有のfront matterと静的情報の仕様もそこに置く。各入口は、このテンプレートに従って資料を自分で書く。ほかのpluginの名前、skill、templateは本文に書かない。

設定は1層の設定file（repositoryの `.harness-plugins/<入口>.config.yml`、`collect-sessions` だけ利用者の `${XDG_CONFIG_HOME:-~/.config}/harness-plugins/collect-sessions.config.yml`）を、各入口の `scripts/config.py check|read`（stdin不要、pathはtoolが固定、stdoutにJSON 1文書、失敗はexit 2と `reason`）が読んでschemaを検査する。schemaの正式な定義は各入口のtoolの `validate_config` で、`config.py` はそれを共有する。同梱既定へのfallbackと層の探索を置かない。`assets/<入口>.config.example.yml` は記入例であり既定値ではない。
