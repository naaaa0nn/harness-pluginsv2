# verification-strategy

**守りたい結果ごとに、どの境界で何を確かめ、どんな証拠で変更を判断するかを設計・評価する plugin です。**

## どういう時に使うか

プロジェクト全体の検証を決める依頼と、一つの変更の完了条件を決める依頼では入口が異なります。実装が終わった後は、期待する検証と実際に取れた証拠を突き合わせます。

- 「設計から運用まで、どこで何を確かめるか整理して」なら `design-verification-strategy`。
- 「この機能を実装する前に、変更を受け入れる証拠を決めて」なら `design-change-verification`。
- 「この業務が外に公開する操作と、呼び手が出会う結果を具体例にして」なら `design-api-test-scenarios`。
- 「実構成でしか確かめられない重要な利用経路を選んで」なら `design-e2e-test-scenarios`。
- 「この決まりを実装のどこで守り、どのテストで確認するか決めて」なら `design-property-placement`。
- 「自動テストの後に何を探索するか決めて」なら `plan-exploratory-testing`。「いまの証拠で変更を十分に検証したか確認して」なら `verify-change`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`design-verification-strategy`](skills/design-verification-strategy/SKILL.md) | 対象リポジトリ、守る結果と制約、既存の設計・検査の証拠 | 仕様設計から運用までの検証戦略、検証手法と範囲、機械で強制する条件 |
| [`design-change-verification`](skills/design-change-verification/SKILL.md) | 対象リポジトリ、変更の目的・範囲・合意、あれば全体戦略 | 今回の変更で確かめる性質、検証する境界と手法、完了を判断する証拠 |
| [`design-api-test-scenarios`](skills/design-api-test-scenarios/SKILL.md) | 対象業務と変更範囲、業務の根拠、対象リポジトリと保存先 | 公開する操作、入力・出力・結果と再送の契約、具体値で確かめる API テストシナリオ |
| [`design-e2e-test-scenarios`](skills/design-e2e-test-scenarios/SKILL.md) | 重要な価値経路、対象リポジトリと変更範囲、保存先 | 実構成で接続から完了まで確かめる少数の E2E シナリオと、下位で担う項目 |
| [`plan-exploratory-testing`](skills/plan-exploratory-testing/SKILL.md) | 変更・機能・リリースの範囲、変更差分と検証証拠、保存先 | 探索する目標と残るリスク、発見を再現と回帰テストへ引き継ぐ計画 |
| [`design-property-placement`](skills/design-property-placement/SKILL.md) | 保証したい性質の出典、設計・モデル・既存テストの根拠、保存先 | 性質ごとに実装で守る持ち場の種類と名前、確かめるテストを対応付けた資料 |
| [`verify-change`](skills/verify-change/SKILL.md) | 守る性質と破れる具体例、変更差分、想定した検証と実績。あれば運用の記録 | 性質ごとに一致・不一致・未確認の根拠を示す評価レポート |

入口のテストは呼び手が観測できる結果を扱います。全体を動かす試験（E2E）には、部品の試験だけでは分からない接続や目的達成を残します。

## 判断を返す先

業務上の約束が決まらない場合は、その判断の持ち主に返します。業務の具体例、設計、モデルの検証結果、実行記録を根拠に、何を確かめ、どの証拠で判定するかを決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin verification-strategy
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
