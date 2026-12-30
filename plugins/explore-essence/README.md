# explore-essence

「例外だらけになってきた」「別々に見えるが、同じことではないか」と感じたときに使う。[`explore-essence`](skills/explore-essence/SKILL.md) は、対象の本質を探究する。いまの捉え方が当然としている前提を見つけ、何を基準に判断するかを変え、例外や個別の規則を同じ理由で説明できるかを確かめる。

新しい捉え方と、それで不要になった例外、新たに区別したもの、共通の理由からは導けず選択として残った決まりを返す。共通の理由で説明できなければ、いまの理解の誤りや不足を疑い、次に何を確かめるかを返す。

対象は業務に限らない。次のような頼み方ができる。

- この料金の決まりは例外が多すぎる。本質は何か。
- このプログラムでは、条件ごとに処理を変える箇所が増え続けている。何を取り違えているのか。
- この三つの規約は、同じことを言っていないか。
- 会議を減らしても、また増える。本当の理由は何か。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin explore-essence
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
