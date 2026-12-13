# skill-authoring

繰り返し頼む仕事の skill を作る、その skill が仕事に効くかを確かめる、記憶や案件の規約を棚卸しするための plugin です。

| 入口 | 使う場面 | 返すもの |
|---|---|---|
| [`author-skill`](skills/author-skill/SKILL.md) | 「この仕事を skill にして」「この skill の判断を直して」 | skill または作らない理由、採らなかった案、評価用の依頼と反例 |
| [`evaluate-skill`](skills/evaluate-skill/SKILL.md) | 「この skill を評価して」「skill あり・なしで比べて」「改訂前より良くなったか」 | 発火と実行の判定、条件ごとの根拠、使える範囲、不要の候補か、改訂で変わった結果 |
| [`triage-agent-memory`](skills/triage-agent-memory/SKILL.md) | 「記憶を棚卸しして」「案件の規約から共通化する判断を選んで」 | 一件ごとの昇格・留置・破棄・未決の提案と根拠 |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、`skill-authoring` を指定します。現在の checkout から導入するには、リポジトリ内で次を実行します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin skill-authoring
```

片方だけに導入するには `--runtime claude` または `--runtime codex` を追加します。
