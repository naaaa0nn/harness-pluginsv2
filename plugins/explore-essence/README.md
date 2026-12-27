# explore-essence

「例外だらけになってきた」「別々に見えるが、同じことではないか」と感じたときに使う。[`explore-essence`](skills/explore-essence/SKILL.md) は、対象の本質を探究する。いまの捉え方が当然としている前提を見つけ、見る中心を替えて、例外や個別の決まりを同じ理由で説明できるかを確かめる。

返るのは、新しい捉え方と、それで要らなくなった例外、新しく分けたもの、選択として残ったものである。うまくまとまらなければ、いまの理解のどこが誤っているか、何をまだ見つけていないかを疑い、次に確かめることが返る。

対象は業務に限らない。次のような頼み方ができる。

- この料金の決まりは例外が多すぎる。本質は何か。
- このクラスは条件分岐が増え続けている。何を取り違えているのか。
- この三つの規約は、同じことを言っていないか。
- 会議を減らしても、また増える。本当の理由は何か。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin explore-essence
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
