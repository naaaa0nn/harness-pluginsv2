# bdd-discovery-and-formulation

**今ある答えを確かめるなら `discover`、まだない答えを選ぶなら `decide`、合意を資料と具体例にするなら `write-*` を使います。** 一つの対話で確かめる問いと選ぶ問いを行き来できます。合意と根拠が揃っている論点は、必要な資料を書く入口に直接渡せます。

## 知りたいことや作りたい資料から入口を選ぶ

「今後は当日中の返答が必要」という当事者の要求を確かめるのは `discover` です。「当日中と翌営業日のどちらを約束するか」の検討は `decide` で行います。どちらを約束するかが決まっていれば、たとえば `write-business-collaboration` で期限と引受け手を資料にできます。資料の違いは[五つの資料の境界](internal/knowledge/SKILL.md#五つの資料の境界)で確認できます。

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`discover`](skills/discover/SKILL.md) | 目的、実際の一件や当事者が望む場面。あれば資料・コード・運用記録 | 根拠のある事実・要求・合意・制約と、残る問い |
| [`decide`](skills/decide/SKILL.md) | 守る結果、既存の答え、選ぶ必要がある問い | 五つの資料に関わる案の比較、推奨と理由、反例、持ち主の決定や未決 |
| [`write-business-knowledge`](skills/write-business-knowledge/SKILL.md) | 合意した業務の目的・責任・定義・決まり | 業務知識。決まりと判断が切り替わる具体例 |
| [`write-business-collaboration`](skills/write-business-collaboration/SKILL.md) | 責任の間で合意した前提・義務・期限 | 業務連携。誰が何を引き受け、相手が何を期待できるか |
| [`write-use-case`](skills/write-use-case/SKILL.md) | 合意した目的、働きかけ、観測できる結果 | ユースケース。達成・未達・回復を確認できる場面 |
| [`write-persistence`](skills/write-persistence/SKILL.md) | 合意した保存事実、論理表、一緒に確定する範囲 | 永続化。競合や中断を含め、変更の前後で確かめられる保証 |
| [`write-query-model`](skills/write-query-model/SKILL.md) | 合意した取得仕様と読み取り元 | 照会。具体的な取得結果と、その結果を根拠から導ける範囲 |

## 判断の持ち主と対象範囲

`discover` で選択が必要と分かった問いは `decide` の論点として残します。採否は、業務の約束なら業務の当事者、データの形なら開発者が決めます。書く入口は、資料の結論が変わる不足を見つけたら、論点と影響を添えて `discover` または `decide` に返します。[共通の記録](internal/knowledge/references/recording.md#書く側は根拠を引き継ぐ)

対象は五つの資料が扱う問いです。画面の表示、実装で責務を分ける方法、対象 DB の索引・ロック・分離レベルなどの物理設計は、それぞれの設計の問いとして扱います。外部の要求や関連資料は利用者が渡したときに、有効な根拠の範囲で参照します。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin bdd-discovery-and-formulation
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
