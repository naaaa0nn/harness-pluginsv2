> 共通の規約は /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/AGENTS.md にある。

# Screen Design

このリポジトリは、画面の骨組みと、その画面を使う利用者の動線を議論する資料の作成を支援する。配布する package は `screen-design` 一つである。

- `draft-screen-skeleton` は、画面の役目、状態、配置とその理由を持つ資料と図を作る。
- `draft-ux-story` は、利用者が目的に進む順序、画面間のつながり、例外時の行き先を持つ資料を作る。画面の図は参照して使う。
- 内部判断 `skeleton-figure` は、二つの入口で共通する作図、参照先の確認、同期と検査を扱う。

入口は、依頼と既存資料を入力に単独で使える。案件の業務上の決まり、配色、置き場は案件の資料と規約に従う。

リポジトリの検査は `bash scripts/validate.sh` を実行する。
