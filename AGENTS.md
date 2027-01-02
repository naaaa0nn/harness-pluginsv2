# harness-pluginsv2

このリポジトリは、Claude Code と Codex に導入する plugin のソースを一つにまとめる。配布と version の単位は、個々の plugin である。作るプロダクトについて、何を作るかからコードまでのどこかを決める plugin は `plugins/product-development/`、対象がプロダクトに限らず、考え方と仕事の進め方を支える plugin は `plugins/foundations/` に置く。複数の plugin が使う知識は `plugins/shared-knowledge/`、共通の保守ツールは `shared/harness-tools/`、開発資料は `shared/docs/` に置く。

## 作業の前に読む資料

- [ハーネスの原則](.agents/rules/harness-principles.md) は、最も少ない分量で最も大きく成果を変えるために、何を書き、どこに置き、変えるときに何をそろえ、だれに添削させるかを定める。
- [配布契約](.agents/rules/plugin-package-contract.md) は、package の配置、公開入口と参照の範囲を定める。
- [検証の規約](.agents/rules/deterministic-validation.md) は、変更に必要な検証と機械が判定する条件を定める。

`internal/` の資料と、長くなった `SKILL.md` の見直しには、このリポジトリだけで使う [`review-internal-knowledge`](.agents/skills/review-internal-knowledge/SKILL.md) を使う。

skill 固有の設計判断は [`author-skill`](plugins/foundations/skill-authoring/skills/author-skill/SKILL.md) が持つ。安全と事前許可は利用者全体の指示に従う。

図の標準は Markdown 本文の Mermaid とする。位置を固定することが意味を保つために必要な図には draw.io を使う。

## 完了判定とリリース

変更後は `scripts/validate.sh` と `git diff --check` を実行し、[検証の規約](.agents/rules/deterministic-validation.md) に従って変更に必要なレビューと評価の根拠を確認する。検査入口はローカルと CI で共通である。

リリースでは対象 plugin に関係する題材で作業成果を評価してから、両 marketplace と両 manifest の version をそろえる。両 runtime で導入した version と配布元を確認する。コマンドは [リリースの手順](README.md#リリースの手順) にある。
