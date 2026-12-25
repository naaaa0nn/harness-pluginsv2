---
name: write-business-collaboration
description: 複数の業務責任の間で、何を前提に誰が何を引き受け、相手が何をいつまで期待できるかを、業務連携の資料と BDD にする。「部門間の約束を整理して」「責任の境界と引継ぎ条件を書いて」に使う。
---

# 複数の責任が頼り合う約束を書く

確定した答えと根拠を[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って受け取る。責任の境界、引受けのきっかけ、期限や途中の結果で変わる保証は[五つの資料の境界から業務連携の知識](../../internal/knowledge/SKILL.md#五つの資料の境界)をたどって照合する。

[テンプレート](assets/templates/business-collaboration.md)に沿って書き、引受けや結果が切り替わる場面を BDD にする。BDD の ID は `BDD-<業務領域>-<番号>` で、番号は業務領域で使っている最大の次を使う。固定節、採番、図は[共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

主体、前提、結果、期限が根拠から確定しない箇所は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。照合で足りるか、約束の持ち主の判断が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。

## 見本

分ける条件が合う見本だけを読み、判断の確かめ方を使う。見本固有の条件や結果は写さない。

| 分ける条件 | 題材 | 見本 |
|---|---|---|
| 別の責任が保証する識別結果を、自分が確定する約束の前提にする | 図書館の貸出 | [窓口で使える識別結果](../../internal/knowledge/examples/write-business-collaboration/verified-fact.md) |
| 依頼の到達で引受けと期限が始まり、未受領と受領後の無応答で回復を担う人が変わる | 購買申請の承認 | [到達の確認と回答期限](../../internal/knowledge/examples/write-business-collaboration/receipt-and-deadline.md) |
| 前の依頼の回答が遅れて届くか再度届き、到着順では適用先を決められない | 倉庫の出荷と集荷 | [回答を適用する明細](../../internal/knowledge/examples/write-business-collaboration/response-identity.md) |
| 一括で依頼しても引受けは明細単位で、一部の不成立や未確認が残る | 倉庫の出荷と集荷 | [明細ごとの引渡しと残りの確認](../../internal/knowledge/examples/write-business-collaboration/partial-fulfillment.md) |
| 定員を知らせる期限と受付を始める約束が両立するか、双方が相手を待つ形にならないかを確かめる | 講座の予約 | [定員の確定と受付開始の約束](../../internal/knowledge/examples/write-business-collaboration/composed-guarantees.md) |
| 前の責任が案件を渡せる状態にすると、次の責任に別の判断を確定する権限が生まれる | 研究助成の選考 | [審査に渡す条件と採否の権限](../../internal/knowledge/examples/write-business-collaboration/transfer-of-authority.md) |
| 相手の事実は参照だけに使い、別の約束の条件を持ち込むと閲覧できる範囲が変わる | 部署宛てのお知らせ | [閲覧と通知に使う条件](../../internal/knowledge/examples/write-business-collaboration/read-without-transfer.md) |
| 引渡し後の訂正を反映する判断と、引渡し時の説明とで使う事実が異なる | 部署宛てのお知らせ | [配布時の所属を照合できる期間と時点](../../internal/knowledge/examples/write-business-collaboration/correction-after-handoff.md) |
| 次の責任が引き受けた仕事の途中で元の定義が更新されても、開始時に受け取った内容を使い続ける | 申込フォームの定義 | [回答中に使う版](../../internal/knowledge/examples/write-business-collaboration/retain-started-version.md) |

## 完了条件

保存先の絶対パスを [業務連携の検査](scripts/business_collaboration.py) の `check` に渡し、BDD の番号、Gherkin の構造、他の資料の BDD への参照を検査する。

確定した約束から BDD の結果を導けることを確かめる。

[同じ一件で保証と次の判断の前提を照合する](../../internal/knowledge/SKILL.md#同じ一件で保証と次の判断の前提を照合する)。資料が[検証を指さない](../../internal/knowledge/SKILL.md#資料から検証を指さない)ことを確かめ、改訂結果は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って報告する。
