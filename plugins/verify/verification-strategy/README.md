# verification-strategy

**検証戦略を設計し、変更の受入に必要な証拠を決め、対象版の証拠から引き渡しを判断します。**

今後の変更に共通する基準は `design-verification-strategy` で決めます。今回の変更を受け入れるために必要な証拠は `design-change-verification` で決めます。試験や運用の記録から引き渡しを判断する仕事は `verify-change` が扱います。

## 依頼できる成果

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`design-verification-strategy`](skills/design-verification-strategy/SKILL.md) | 対象プロジェクト、守る結果と制約、既存の設計・検査・運用の根拠 | 次の判断までに揃える証拠と、繰り返し使う検証の分担 |
| [`design-change-verification`](skills/design-change-verification/SKILL.md) | 変更の目的・範囲・合意、あれば全体戦略 | 今回の受入判断に必要な条件と証拠、追加の回帰確認の提案 |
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
