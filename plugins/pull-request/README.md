# pull-request

**PR の競合では両側の目的と両立条件を調べ、レビューでは指摘を既存の契約と再現結果に照らして判断する plugin です。** 修正を依頼された場合は、その範囲で変更して検証します。

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`resolve-pr-conflicts`](skills/resolve-pr-conflicts/SKILL.md) | 対象ブランチまたは PR と取り込み先、関連する実装・テスト・履歴 | 両側の目的と解消案。解消までの依頼では検証結果と変更済みの作業ツリー |
| [`respond-to-pr-review`](skills/respond-to-pr-review/SKILL.md) | 対象 PR、差分、レビューコメント、すでに確定した採否があればその根拠 | 指摘ごとの採否と理由。修正までの依頼では確定した採用分の変更と検証結果 |

競合の説明や指摘の評価だけでも使えます。競合する受入条件や、採用によって変わる保証に判断が必要な場合は、選択肢と影響を仕様の持ち主へ返します。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin pull-request
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
