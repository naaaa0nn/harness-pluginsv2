# grill

「この案を詰めたい」「私が決めることだけ聞いて」と頼まれたときに使う。[`grill`](skills/grill/SKILL.md) は、資料で決まることを前提にし、依頼に必要な判断を対話で確かめる。

対話にいなかった担当者へ、誰が何を決めたか、その根拠、残る未決と確認先を引き継げる。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin grill
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。

`business-core`、`technical-design`、`user-experience` の入口は、人にしか決められない問いをこの plugin の対話で確かめる。それらを使うなら、`grill` も導入する。
