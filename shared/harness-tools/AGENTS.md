# harness-tools の変更

リポジトリ全体の [作業規約](../../AGENTS.md) に従う。配布物の検査は [配布契約](../../.agents/rules/plugin-package-contract.md) を基準にし、受け取る側で壊れる条件を検査する。機能テストはスクリプトと導入処理の振る舞いを確かめる。指示内容や作業成果の判断には [検証の規約](../../.agents/rules/deterministic-validation.md) を使う。

変更はルートの `scripts/validate.sh` と `git diff --check` で確認する。導入とリリースの処理は使い捨ての設定と fixture で検証する。利用者向けの操作は [リポジトリの README](../../README.md) が持つ。
