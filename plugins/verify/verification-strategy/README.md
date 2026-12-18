# verification-strategy

**テストは、守る結果の違反を見分ける証拠を得る手段である。**

## 原則

原則の判断と理由は [検証の原則](internal/verification-principles/SKILL.md) に置く。

1. 違反を作れない形にする
2. 利用者に届く違反から配分する
3. 一つの約束に一つの主担当を置く
4. 公開の振る舞いを実物で観測する
5. 期待値を独立した根拠で決める
6. 同じ条件を再現する
7. 判断に間に合う順で回す
8. 失敗から破れた約束を特定する
9. テストの存在と観測した証拠を分ける

## 入口と使う原則

| 入口 | 原則 |
|---|---|
| [design-verification-strategy](skills/design-verification-strategy/SKILL.md) | 1、2、3、4、7、9 |
| [design-change-verification](skills/design-change-verification/SKILL.md) | 1、2、3、5、7、8、9 |
| [design-api-test-scenarios](skills/design-api-test-scenarios/SKILL.md) | 3、4、5、6、8、9 |
| [design-e2e-test-scenarios](skills/design-e2e-test-scenarios/SKILL.md) | 2、3、4、6、7、9 |
| [design-property-placement](skills/design-property-placement/SKILL.md) | 1、3、4、5、6、8 |
| [plan-exploratory-testing](skills/plan-exploratory-testing/SKILL.md) | 2、3、4、5、6、8 |
| [verify-change](skills/verify-change/SKILL.md) | 2、4、5、6、8、9 |
| [review-mutation-results](skills/review-mutation-results/SKILL.md) | 2、3、5、6、7、8、9 |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)で、plugin 名に `verification-strategy` を指定する。
