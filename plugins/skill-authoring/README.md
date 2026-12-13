# skill-authoring

**繰り返す仕事をエージェントに任せるための判断の指示（skill）を作り、エージェントの記憶や案件の規約から共通化できる判断を選ぶ plugin です。**

## どういう時に使うか

別の題材でもエージェントが同じ判断を外すときや、案件に溜まった記憶の置き場を見直すときに使います。

- 「この仕事を繰り返し頼むので、似ている別の依頼と区別できる skill にして」なら `author-skill`。
- 「この skill の範囲を見直して。条件の違いで答えが切り替わる例で確かめて」なら `author-skill`。
- 「記憶を棚卸しして、共通の plugin に昇格する判断と案件に留める判断を提案して」なら `triage-agent-memory`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`author-skill`](skills/author-skill/SKILL.md) | 対象リポジトリと規約、依頼と対象 skill、実際の利用場面・似た例・反例 | リポジトリの契約に沿う自己完結した skill、典型例・負例・境界例での確認結果 |
| [`triage-agent-memory`](skills/triage-agent-memory/SKILL.md) | 記憶の置き場と対象リポジトリ、昇格先を探す plugin の作業場所、資料の保存先 | 昇格提案・案件に留める・破棄提案を、根拠と提案先付きでまとめた資料 |

skill の境界は、工程の数より、独立して必要な成果が一つかで決めます。本文には、エージェントが自分では外しやすい判断と、その判断が変わる条件を置きます。

棚卸しは提案までを扱います。複数の skill の組み合わせ、案件の規約そのものの設計、人向け資料の執筆は対象外です。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin skill-authoring
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
