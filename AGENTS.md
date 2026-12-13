# harness-pluginsv2

このリポジトリは、Claude Code と Codex に導入する plugin のソースを一つにまとめる。配布と版の単位は `plugins/<plugin名>/` にある個々の plugin である。共通の保守ツールは `shared/harness-tools/` に置く。

## 作業の前に読む資料

- [ハーネスの原則](.agents/rules/harness-principles.md) は、判断と指示をどこに持つかを定める。
- [検査の境界](.agents/rules/deterministic-validation.md) は、検査の対象と意味評価の境界を定める。
- [配布契約](.agents/rules/plugin-package-contract.md) は、package の配置と参照の範囲を定める。
- [評価の規約](.agents/rules/evaluation-cases.md) は、五つの題材、固定入力、採点の判断を定める。

skill 固有の設計判断は `author-skill` が持つ。安全と事前許可は利用者全体の指示に従う。

## 完了判定とリリース

変更後はリポジトリの `scripts/validate.sh` と `git diff --check` を実行し、変更した資料・実装が目的に合うことを確認する。ローカルと CI は同じ検査入口を使う。機能テストを追加するときは、利用者の仕事中に使う機能と守る結果を対応させる。

リリースでは指定された plugin の版を両 marketplace と両 manifest で更新する。対象の版と配布元を両 runtime で確認するまでを一つの作業とする。コマンドは [導入とリリースの手順](README.md) にある。
