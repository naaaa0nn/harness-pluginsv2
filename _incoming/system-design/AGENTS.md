> 共通の規約は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# system-design

この repository は、要件と非機能要件を根拠付きで書き、その成果からクラウドのインフラ構成を設計する skill を配布する。インストール対象は package `system-design` 一つで、公開入口は二つである。`discover-requirements` は要件と非機能要件の二つの資料型を扱い、発見と定式化を同じ入口で行って、深さは立てる論点で分ける。`design-cloud-architecture` はクラウドの構成を設計し、構成図を draw.io で描く。

- 資料は入口が書いて保存する Markdown 1 本と、その資料の `.assets/` に置く draw.io の図だけである。三つの型（requirements-discovery、non-functional-requirements、cloud-architecture）のテンプレートと見本は、その型を書く skill の `assets/templates/<型>.md` と `assets/examples/<型>.example.md` が持つ。検査スクリプトは、テンプレートの「検査が読む目印」だけを読み、見出しの文言を読まない。
- AWS と GCP の構成図の必須要素と `.drawio.svg` への書き出し方は、`design-cloud-architecture` の references が持つ。文章の書き方と図一般の描き方は、入力で受け取る書き方の規範と図の描き方の規範が持つ。テンプレートと見本には、型にしかない判断だけを書き、一般的な書き方を写さない。
- 資料は、結論を先頭に置いた、今のあるべき姿だけを書く。インフラ構成は、題名のすぐ下に構成図を置く。要求ごとの ID、追跡の表、決定の番号、Mermaid は使わない。
- 用語の持ち主は入力の業務知識の資料のユビキタス言語で、この repository は独自の用語集を持たない。
- 事実、決めたこと、推定や仮置き、未確認を文の言い方で区別し、根拠のない値やクラウドの仕様を確定事項として補わない。
- `design-cloud-architecture` は、利用者が明示した provider（`aws` か `gcp`）を入力で受け取り、既定値を持たない。要求や品質目標の独断の変更、論理 DB 設計、IaC、deploy は行わない。
- 案件固有の値（特定サービスの用語、閾値、採用技術）を既定値や見本の正解にしない。
