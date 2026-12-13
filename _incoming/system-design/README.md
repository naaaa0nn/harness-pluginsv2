# システム設計

要件と非機能要件を先に資料にし、その根拠からクラウドのインフラ構成を決める、Claude Code と Codex の両方で使える plugin です。公開するのは `system-design@system-design` の一つの package で、入口は二つあります。

`discover-requirements` は、要件（requirements-discovery）と非機能要件（non-functional-requirements）のうち依頼された型の資料を一本、作るか深めます。作るか深めるかは同じ入口で扱い、どの論点を立てるかで分けます。要件は誰が何を得るかと範囲を、非機能要件は守る順位、規模と負荷の値、速さや復旧や費用の目標を持ち、同じ値を二つの資料に写しません。

`design-cloud-architecture` は、利用者が指定したプロバイダー（`aws` か `gcp`）と二つの資料から、構成図を先頭に置き、選んだ理由と比べた候補、障害時の振る舞い、費用の見込みを持つインフラ構成の資料を作ります。プロバイダーは推測せず、指定が無ければ止まります。

どちらの資料も、結論を先頭に置いた、今のあるべき姿だけを書きます。要求ごとの ID、追跡の表、決定の番号、検討の経過は書きません。三つの型（requirements-discovery、non-functional-requirements、cloud-architecture）のテンプレートと見本は、その型を書く入口の `assets/templates/` と `assets/examples/` にあります。AWS と GCP の構成図の必須要素と `.drawio.svg` への書き出し方は、`design-cloud-architecture` が自分の参照資料に持ちます。文章の書き方と図一般の描き方は、入力で受け取った書き方の規範と図の描き方の規範に従います。図は定義を埋め込んだ `.drawio.svg` として資料の `.assets/` に置くので、draw.io で開いて直せます。どちらの入口も、テンプレートに従って資料を書いて保存し、保存した資料に検査を一回かけます。検査が読むのは、この plugin の各型のテンプレートにある「検査が読む目印」（題名と冒頭の本文、図のファイルとその置き場、Mermaid が無いこと、インフラ構成では題名のすぐ下の構成図）だけで、見出しの文言は読みません。資料の中身が妥当かは、エージェントが読んで評価します。語は入力の業務知識の資料が持つユビキタス言語に従い、この plugin は独自の用語集を持ちません。

この plugin は、プロダクトの北極星や戦略、業務知識や BDD、画面、API、データモデル、DDL、IaC を作りません。ほかの plugin には依存しません。利用者の答えで結論が変わる論点は、利用者に直接問わず、論点、具体例か反例、選択肢、推奨と理由を未決として返して止まります。ほかの仕事の成果（業務知識の資料、書き方の規範、図の描き方の規範、利用者の決定）は入力として受け取ります。

## 配布構造

Codex の marketplace は `.agents/plugins/marketplace.json`、Claude Code の marketplace は `.claude-plugin/marketplace.json`、配布する package は `plugins/system-design` です。

## 検証

`bash scripts/validate.sh` は、兄弟 checkout の `../harness-tools` による package の構造検査、各入口の SKILL.md から自分の reference へ届くことと兄弟の入口の path を書かないことの検査、検査 script の正例と反例の test を確かめます。正例は `tests/fixtures/` にあります。harness-tools の checkout が無ければ止まります。CI は `.github/workflows/validate.yml` から同じ command を実行します。
