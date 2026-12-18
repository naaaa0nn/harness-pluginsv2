# verification-strategy

**誰にどんな違反が届くかから逆算し、最も内側の観測できる境界にテストを置きます。** 業務判断は集約の速いテスト、保存と競合は実 DB、確定範囲はユースケース、公開契約は入口が担います。E2E は利用者が結果を得るまでのつながりを確かめます。

期待値は合意した仕様から取り、実装前に違反で赤になるか、通常検査の後に変異を拾えるかを点検します。引き渡しは、対象版で違反が起き得る条件を作り、結果を観測した証拠で判断します。[共有する検証の原則](internal/judge-verification-evidence/SKILL.md)

## 依頼できる成果

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`design-verification-strategy`](skills/design-verification-strategy/SKILL.md) | 対象プロジェクト、守る結果と制約、既存の設計・検査・運用の根拠 | リスクに応じた層・サイズの配分、実物と代替、証拠が揃う時点 |
| [`design-change-verification`](skills/design-change-verification/SKILL.md) | 変更の目的・範囲・合意、あれば全体戦略 | 今回の受入条件ごとの主担当と観測、追加の回帰確認の提案 |
| [`design-api-test-scenarios`](skills/design-api-test-scenarios/SKILL.md) | 対象業務と変更範囲、業務の根拠、対象リポジトリと保存先 | 公開する操作、入力・出力・結果と再送の契約、具体値で確かめる API テストシナリオ |
| [`design-e2e-test-scenarios`](skills/design-e2e-test-scenarios/SKILL.md) | 重要な利用経路、対象リポジトリと変更範囲、保存先 | 実構成で接続を通し、利用者が得る結果で完了を判定する E2E シナリオ |
| [`plan-exploratory-testing`](skills/plan-exploratory-testing/SKILL.md) | 変更・機能・リリースの範囲、既存の検証証拠と使える時間・環境、保存先 | 次に探る未知と、発見を再現と回帰確認へ渡す計画 |
| [`design-property-placement`](skills/design-property-placement/SKILL.md) | 保証したい性質の出典、設計・モデル・既存テストの根拠、保存先 | 性質ごとに、実装で守る境界と確かめるテストを対応付けた資料 |
| [`verify-change`](skills/verify-change/SKILL.md) | 対象の変更・版・環境、合意した条件、試験や運用の記録 | 引き渡しを進める、止める、保留する判断と根拠 |
| [`review-mutation-results`](skills/review-mutation-results/SKILL.md) | 変更差分、対象版の通常検査、合意した仕様、あれば変異ごとの実行結果 | 生き残りごとの判断と根拠、足すべきテストと守る結果 |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin verification-strategy
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
