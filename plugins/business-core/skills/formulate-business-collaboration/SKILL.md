---
name: formulate-business-collaboration
description: 複数の業務責任の間で、何を前提に誰が何を引き受け、相手が何をいつまで期待できるかを、業務連携の資料と BDD に定式化する。「部門間の約束を整理して」「責任の境界と引き継ぎ条件を書いて」に使う。
---

# 複数の責任が頼り合う約束を書く

確定した答えと根拠を[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って受け取る。責任の境界、引き受けのきっかけ、期限や途中の結果で変わる保証は[六つの資料の境界から業務連携の知識](../../internal/knowledge/SKILL.md#六つの資料の境界)をたどって照合する。

[テンプレート](assets/templates/business-collaboration.md)に沿って書く。

**責任の間のやりとりは、シーケンス図で示す。** 一場面ずつの BDD だけでは、次が誰の番で、届かないときに誰が続けるかを読み手が組み立てることになるからである。一往復で終わる約束には置かない。どの前提で引き受けが分かれるかだけを示すならフロー図にする。描き方は[図の規約](../../internal/knowledge/references/figures.md)に従う。

引き受けや結果が切り替わる場面は BDD にする。BDD の ID は `BDD-<業務領域>-<番号>` で、番号は業務領域で使っている最大の次を使う。固定節、採番、図は[共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

主体、前提、結果、期限が根拠から確定しない箇所は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。照合で足りるか、約束の持ち主の判断が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。

## 見本

分ける条件が合う見本だけを読み、判断の確かめ方を使う。見本固有の条件や結果は写さない。どの見本がなぜあるかは [見本の分かれ方](assets/examples/README.md) が持つ。

## 完了条件

保存先の絶対パスを [業務連携の検査](scripts/business_collaboration.py) の `check` に渡し、BDD の番号、Gherkin の構造、ほかの資料の BDD への参照、シーケンス図の登場する人と BDD の ID を検査する。

確定した約束から BDD の結果を導けることを確かめる。

[同じ一件で保証と次の判断の前提を照合する](../../internal/knowledge/SKILL.md#同じ一件で保証と次の判断の前提を照合する)。資料が[検証を指さない](../../internal/knowledge/SKILL.md#資料から検証を指さない)ことを確かめ、改訂結果は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って報告する。
