# harness-tools

このディレクトリには、全 plugin の配布契約検査、個別の導入・リリース、再現テストを置く。共通の検査入口はリポジトリ直下の [検査スクリプト](../../scripts/validate.sh) である。

| 対象 | 実装 |
|---|---|
| 両 marketplace と配布物の整合、`plugins/` の直下が二つの分類と共通の知識だけであること、リンクと実行先の実在、構文、本文と plugin 別のテストがほかの plugin を名前で指していないこと | [共通の配布契約検査](tools/validate-plugin-repository.py) |
| 資料のリンクが指す、同じリポジトリの中のファイルと見出しの実在 | [リンク先の検査](tools/check-links.py) |
| 共通の知識を、使う plugin へコピーすることと、コピーがそろっていること | [共通の知識のコピー](tools/sync-shared-knowledge.py) |
| 資料の太字の `**` が、表示で組になること | [太字の検査](tools/check-emphasis.py) |
| `SKILL.md` の行数と、`internal/` の資料ごとの参照元の一覧（合否は付けない） | [行数と参照元の一覧](tools/list-skill-sizes.py) |
| workflow の外部 Action の固定 | [workflow の検査](tools/check-workflow-actions.py) |
| plugin の導入・更新と確認 | [導入処理](tools/install-plugins.py) |
| 中身が変わったのに version が同じ plugin を、リリースの前に挙げること | [version の上げ忘れの検査](tools/check-version-bump.py) |
| 指定した plugin の version の更新 | [リリース処理](tools/release.py) |
| 配布契約と配布ツールの回帰、plugin 別の機能テスト | [テスト](tests/) |

## テストを置く場所

共通の契約違反や導入・リリースの回帰は `tests/` に置く。plugin 固有の機能は、配布ディレクトリと同じ名前の `tests/plugins/<plugin名>/` に置く。plugin 名は分類をまたいで重ならないので、ここでは分類で分けない。plugin 別のテストが読むのは、自分の plugin、`plugins/shared-knowledge/`、このディレクトリの道具だけにする。ほかの plugin の資料を直している途中というだけで、落ちないようにするためである。複数の plugin で使う検査の部品は、plugin を指さない形で `tests/` に置き、対象は使う側のテストが渡す。検査入口は、両方の直下にある `test*.py` と `test*.sh` を実行する。

開発環境の前提と実行方法は [リポジトリの開発手順](../../README.md#開発) にある。指示内容は [検証の規約](../../.agents/rules/deterministic-validation.md) に従ってレビューし、作業成果は判定と根拠を残す。
