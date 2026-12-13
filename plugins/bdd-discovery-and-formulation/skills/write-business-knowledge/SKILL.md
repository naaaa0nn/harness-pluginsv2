---
name: write-business-knowledge
description: 合意済みの業務の目的と責任、概念、事実、条件と結果を業務知識として定式化する。「業務知識を書いて」「確定した業務ルールを資料に反映して」と頼まれたときに使う。
---

# 業務知識を書く

一つの資料は、一つの業務責任を扱う。合意やそこから導いた答えは[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って読む。何が業務の決まりに当たり、どの種類の決まりかは[業務知識](../../internal/knowledge/SKILL.md#五つの資料の境界)で確かめる。決まりは定義箇所に置き、使う箇所は名前で指す。他の業務の決まりは、名前と持ち主の資料へのリンクで指す。

[テンプレート](assets/templates/business-knowledge.md)の各節の責任と[定義・導出の表記](references/notation.md#定義と導出の表記)に従う。

固定節と該当しない節の書き方は[同梱書式の共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

## 見本

分ける条件が合う見本だけを読み、判断の確かめ方を使う。見本固有の条件や結果は写さない。

| 分ける条件 | 見本 |
|---|---|
| 構成要素どうしの関係で定義の成立可否が変わる | [定義の整合性](assets/examples/definition.md) |
| 同じ対象の設定値を変え、同値の指定も成立する | [単純な設定](assets/examples/simple-setting.md) |
| 期限ちょうどで判断する役割と義務が変わる | [期限と義務](assets/examples/deadline-obligation.md) |
| 対象の状態を変える行為がなく、値の等しさと成立範囲を定める | [値の定義](assets/examples/value-type.md) |
| 数量の境と丸めが計算の答えを変える | [計算](assets/examples/calculation.md) |
| 一括の実施が同じでも明細ごとに成立・拒否・未確認が分かれる | [一括処理](assets/examples/batch-dispatch.md) |
| 状態変更がなくても、誰がどの対象を取得できるかが変わる | [読み取り中心](assets/examples/read-centered.md) |
| 個別に成立しうる要求が重なり、共通の上限を超えうる | [同時申込](assets/examples/concurrent-reservation.md) |
| 同じ対象をもう一度扱うと、別の約束が成立し状態が移る | [個体の成立・遷移・終了](assets/examples/entity-lifecycle.md) |
| 同じ対象時点でも、訂正を知っているかで説明が変わる | [訂正と後からの説明](assets/examples/retrospective-correction.md) |
| 応募条件から拒否理由が一意に決まり、条件を満たした後は権限を持つ人が採否を選ぶ | [裁量と重なる拒否理由](assets/examples/discretion-and-overlapping-rejections.md) |
| 先に導いた区分で、後の計算に使う値が変わる | [導出の連鎖](assets/examples/chained-derivation.md) |

## 図で判断の根拠を示す

[図の共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。どの決まりを図にし、どこに置くかは[業務判断を図にする](references/notation.md#業務判断を図にする)に従う。

## 参照される番号を保つ

状態不変条件に番号を付け、業務シナリオの ID は `BDD-BK` の種別を使う。[採番と参照の共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

## 足りない根拠と食い違いを扱う

渡された合意と関連資料から、業務の責任、条件と結果、状態の移り方、導出の答えが決まるかを確かめる。「止めない」「続ける」という合意だけがあり、その間に何を根拠にどう判断するかが決まらない場合も、共通の区別に従って記録する。

答えが足りない箇所は[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。決まりを導けるか、持ち主の判断が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。利用者の指示で根拠の確認に使う仮置きは、資料でも仮置きと明記する。

## 完了条件

保存先の絶対パスを `scripts/business_knowledge.py check` に渡し、番号、Gherkin の構造、資料への参照を検査する。

冒頭から、誰が何をできるようになるか、業務が何を守り、崩れると誰が何に困るかを説明できることを確かめる。本文から業務シナリオの結果を導けること、定義と参照および図表の名前と結果が対応することを確かめる。行為や導出を場合分けしたときは、業務で起こりうる条件と照らして、結論が定まらない場面を探す。

[同じ一件で保証と次の判断の前提を照合する](../../internal/knowledge/SKILL.md#同じ一件で保証と次の判断の前提を照合する)。改訂結果は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って報告する。
