# skill-authoring

繰り返し頼む仕事の skill を作る、その skill が仕事に効くかを確かめる、記憶や案件の規約を棚卸しするための plugin です。

| 入口 | 使う場面 | 返すもの |
|---|---|---|
| [`author-skill`](skills/author-skill/SKILL.md) | 「この仕事を skill にして」「この skill の判断を直して」 | skill または作らない理由、採らなかった案、評価用の依頼と反例 |
| [`evaluate-skill`](skills/evaluate-skill/SKILL.md) | 「この skill は本当に効くか確かめて」「題材を用意して検証して」 | 採る・直す・要らないの判断、条件ごとの比較、試していない範囲 |
| [`triage-agent-memory`](skills/triage-agent-memory/SKILL.md) | 「記憶を棚卸しして」「案件の規約から共通化する判断を選んで」 | 一件ごとの昇格・留置・破棄・未決の提案と根拠 |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、`skill-authoring` を指定します。現在の checkout から導入するには、リポジトリ内で次を実行します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin skill-authoring
```

片方だけに導入するには `--runtime claude` または `--runtime codex` を追加します。
