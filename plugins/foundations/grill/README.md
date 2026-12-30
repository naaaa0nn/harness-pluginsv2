# grill

「この案を詰めたい」「私が決めることだけ聞いて」と頼まれたときに使う。[`grill`](skills/grill/SKILL.md) は、資料で決まることを前提にし、依頼に必要な判断を対話で確かめる。

対話にいなかった担当者へ、誰が何を決めたか、その根拠、残る未決と確認先を引き継げる。

## ほかの plugin と組み合わせる

この plugin は単独で使える。

| 組み合わせる plugin | 受け取るもの、渡すもの | 良くなること | 無いとき |
|---|---|---|---|
| `security-design` | 受け取る：答えで守りが変わる一件と、案ごとに失うもの。渡す：決めた人、根拠、残る未決 | 先の答えで次の問いを選べ、決める人が答える数が減る | 守りを決める人が、一件ずつ直接確かめる |
| `business-core`、`technical-design`、`user-experience` | 受け取る：答えによって業務の決まり、設計案、使う人が用事を終える方法や届くもののいずれかが変わる問い。渡す：決めた人、根拠、残る未決 | 決めた答えと根拠を、そのまま資料に書ける | 依頼と資料から、人が決めることを選ぶ |
| `work-while-away` | 受け取る：離れている間に残った、決めてほしい一件。渡す：決めた人、根拠、残る未決 | 未決の問いが多いときに、先に答えが要るものから決められる | 依頼と資料から、人が決めることを選ぶ |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin grill
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
