---
name: write-business-knowledge
description: 合意済みの業務の目的と責任、概念、事実、条件と結果を業務知識として定式化する。「業務知識を書いて」「確定した業務ルールを資料に反映して」と頼まれたときに使う。
---

# 業務知識を書く

一つの資料は、一つの業務責任を扱う。合意やそこから導いた答えは[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って読む。何が業務の決まりに当たり、どの種類の決まりかは[業務知識](../../internal/knowledge/SKILL.md#五つの資料の境界)で確かめる。決まりは定義箇所に置き、使う箇所は名前で指す。他の業務の決まりは、名前と持ち主の資料へのリンクで指す。

[性質で選んだテンプレート](#業務の性質でテンプレートを選ぶ)の各節の責任と[定義・導出の表記](references/notation.md#定義と導出の表記)に従う。

どちらのテンプレートでも節はすべて残し、確かめて当てはまらなかった節には「該当なし。<理由>」の一行を書く。省くと、確かめて無かったのか、確かめ忘れたのかを読み手が区別できない。採番と図は[同梱書式の共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

## 業務の性質でテンプレートを選ぶ

最初に「操作や時間の経過によって同じ対象の進行段階が移り、その段階に応じてできる操作や負う義務が変わるか」を問う。

| 答え | 起きていること | テンプレート |
|---|---|---|
| 変わらない | 値を登録・変更・削除する業務で、同じ対象の進行段階による操作や義務の変化がない | [値を置き換える業務](assets/templates/value-replacement.md) |
| 変わる | 同じ対象が承認待ちや掲載終了などの段階に移り、できる操作や負う義務が変わる | [業務知識](assets/templates/business-knowledge.md) |

登録で一件が生まれ、削除でなくなることや、参照されている間は消せないことだけなら、値を置き換える業務に当たる。先の日付から使う値が切り替わることや、済んだ結果に前の値を保つことも「使われ方」で扱う。件数などの事実から導ける区分（満席など）で操作が拒まれることは進行段階ではなく、状態不変条件と導出で扱う。同じお知らせが掲載終了に移って編集できなくなるなら、時間の経過で同じ対象にできる操作が変わるため、業務知識のテンプレートを使う。

値を置き換える業務の資料は、値を使う判断を中心に書く。設定や一覧は、使う人の結果を変えて初めて意味を持つからである。値の項目と変更だけを書くと、変えたときに誰に何が起きるかを読み手が確かめられない。

値の置き換えに計算を伴う場合は、値を置き換える業務のテンプレートに「導出」を足して計算を定める。値の置き換えがなく、計算や閲覧だけを定める業務は、業務知識のテンプレートを使う。

値の置き換えと、同じ対象の進行段階に応じて操作や義務が変わる業務が混ざる場合は、別の責任なら資料を分ける。一つの責任で両方を担うなら、業務知識のテンプレートを使う。

選んだテンプレートと、問いの答えを報告に一行で示す。

## 目的から判断を導けるように書く

目的は、決まりに書いていない場面でどちらを選ぶかを、読み手が導くための節である。[目的と責任の書き方](references/purpose-and-responsibility.md)に従い、目的だけを読んで片方の選択を外せるかを確かめる。

## 見本

分ける条件が合う見本だけを読み、判断の確かめ方を使う。見本固有の条件や結果は写さない。

| 分ける条件 | 題材 | 見本 |
|---|---|---|
| 構成要素どうしの関係で定義の成立可否が変わる | 申込フォームの定義 | [定義の整合性](../../internal/knowledge/examples/write-business-knowledge/definition.md) |
| 値を変えても、その値で済んだ判断の結果は保たれる | 部署宛てのお知らせ | [単純な設定](../../internal/knowledge/examples/write-business-knowledge/simple-setting.md) |
| 値を変えると、前の値を使った人への結果をやり直す | 倉庫の出荷と集荷 | [やり直しを伴う設定](../../internal/knowledge/examples/write-business-knowledge/setting-with-rework.md) |
| 同じ申請の進行段階が期限ちょうどに移り、判断する役割と義務が変わる | 購買申請の承認 | [期限と義務](../../internal/knowledge/examples/write-business-knowledge/deadline-obligation.md) |
| 対象の状態を変える行為がなく、値の等しさと成立範囲を定める | 倉庫の出荷と集荷 | [値の定義](../../internal/knowledge/examples/write-business-knowledge/value-type.md) |
| 数量の境と丸めが計算の答えを変える | 倉庫の出荷と集荷 | [計算](../../internal/knowledge/examples/write-business-knowledge/calculation.md) |
| 一括の実施が同じでも明細ごとに成立・拒否・未確認が分かれる | 倉庫の出荷と集荷 | [一括処理](../../internal/knowledge/examples/write-business-knowledge/batch-dispatch.md) |
| 状態変更がなくても、誰がどの対象を取得できるかが変わる | 部署宛てのお知らせ | [読み取り中心](../../internal/knowledge/examples/write-business-knowledge/read-centered.md) |
| 成立済みの件数が業務で決まる上限に達すると、次の要求を拒む | 講座の予約 | [定員の上限](../../internal/knowledge/examples/write-business-knowledge/capacity-limit.md) |
| 操作で同じ貸出の進行段階が移り、できる操作や義務が変わる | 図書館の貸出 | [個体の成立・遷移・終了](../../internal/knowledge/examples/write-business-knowledge/entity-lifecycle.md) |
| 同じ対象時点でも、訂正を知っているかで説明が変わる | 部署宛てのお知らせ | [訂正と後からの説明](../../internal/knowledge/examples/write-business-knowledge/retrospective-correction.md) |
| 応募条件から拒否理由が一意に決まり、条件を満たした後は権限を持つ人が採否を選ぶ | 研究助成の選考 | [裁量と複数の拒否理由](../../internal/knowledge/examples/write-business-knowledge/discretion-and-multiple-rejections.md) |
| 先に導いた区分で、後の計算に使う値が変わる | 倉庫の出荷と集荷 | [導出の連鎖](../../internal/knowledge/examples/write-business-knowledge/chained-derivation.md) |
| 決まりの内容を外部の定めが指定していて、困りごとからは導けない | シフト勤務の休憩 | [定めが理由の業務](../../internal/knowledge/examples/write-business-knowledge/statutory-requirement.md) |

## 図で判断の根拠を示す

[図の共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。どの決まりを図にし、どこに置くかは[業務判断を図にする](references/notation.md#業務判断を図にする)に従う。

## 参照される番号を保つ

状態不変条件に番号を付け、業務シナリオに `BDD-<業務領域>-<番号>` の ID を付ける。[採番と参照の共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

## 足りない根拠と食い違いを扱う

渡された合意と関連資料から、業務の責任、条件と結果、状態の移り方、導出の答えが決まるかを確かめる。「止めない」「続ける」という合意だけがあり、その間に何を根拠にどう判断するかが決まらない場合も、共通の区別に従って記録する。

答えが足りない箇所は[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。決まりを導けるか、持ち主の判断が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。利用者の指示で根拠の確認に使う仮置きは、資料でも仮置きと明記する。

## 完了条件

保存先の絶対パスを `scripts/business_knowledge.py check` に渡し、番号、Gherkin の構造、資料への参照を検査する。

冒頭から、誰が何をできるようになるか、業務が何を守り、崩れると誰が何に困るかを説明できることを確かめる。本文から業務シナリオの結果を導けること、定義と参照および図表の名前と結果が対応することを確かめる。行為や導出を場合分けしたときは、業務で起こりうる条件と照らして、結論が定まらない場面を探す。

[同じ一件で保証と次の判断の前提を照合する](../../internal/knowledge/SKILL.md#同じ一件で保証と次の判断の前提を照合する)。資料が[検証を指さない](../../internal/knowledge/SKILL.md#資料から検証を指さない)ことを確かめ、改訂結果は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って報告する。聞き取りの事実がシステムの中の資料の問い（操作の重なり、記録の消失、再送、途中で止まることなど）に当たるときは、業務知識に書かず、報告で渡す先の資料とその事実を返す。
