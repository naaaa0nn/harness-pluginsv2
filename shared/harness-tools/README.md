# harness-tools

このディレクトリには、全 plugin の配布契約検査、個別の導入・リリース、再現テストを置く。共通の検査入口はリポジトリ直下の [検査スクリプト](../../scripts/validate.sh) である。

| 対象 | 実装 |
|---|---|
| 両 marketplace と配布物の整合、リンクと実行先の実在、構文 | [共通の配布契約検査](tools/validate-plugin-repository.py) |
| 資料のリンクが指す、同じリポジトリの中のファイルと見出しの実在 | [リンク先の検査](tools/check-links.py) |
| 資料の太字の `**` が、表示で組になること | [太字の検査](tools/check-emphasis.py) |
| workflow の外部 Action の固定 | [workflow の検査](tools/check-workflow-actions.py) |
| plugin の導入・更新と確認 | [導入処理](tools/install-plugins.py) |
| 指定した plugin の version の更新 | [リリース処理](tools/release.py) |
| 配布契約と配布ツールの回帰、plugin 別の機能テスト | [テスト](tests/) |

## テストを置く場所

共通の契約違反や導入・リリースの回帰は `tests/` に置く。plugin 固有の機能は、配布ディレクトリと同じ名前の `tests/plugins/<plugin名>/` に置く。検査入口は、両方の直下にある `test*.py` と `test*.sh` を実行する。

開発環境の前提と実行方法は [リポジトリの開発手順](../../README.md#開発) にある。指示内容は [検証の規約](../../.agents/rules/deterministic-validation.md) に従ってレビューし、作業成果は [共通の評価記録の型](../validation-cases/README.md#評価記録の型) で判定と根拠を残す。
