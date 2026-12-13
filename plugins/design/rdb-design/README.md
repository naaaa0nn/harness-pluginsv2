# rdb-design

RDB物理設計の全体や個別の設計判断について、保存・取得の保証が成り立つ条件と確かめ方を示します。

[設計の入口](skills/design-rdb-physical/SKILL.md)には、依頼したい結果と、対象のRDBや版、業務や論理設計で決まっていることを渡します。現在や履歴をどう読めるか、同時に変更しても何が守られるかを示します。容量とパーティション、バックアップと復旧も依頼の範囲に応じて扱います。

設計資料には、保証を守る仕組みと破れる条件、確かめ方、保留した判断が残ります。具体的な SQL を示す場合は、対象版でその記法が成立する根拠も示します。設計全体を頼んだ場合はテンプレートの節を残し、個別の判断を頼んだ場合はその判断に必要な内容をまとめます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin rdb-design
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
