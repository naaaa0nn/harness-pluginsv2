---
name: formulate-business-knowledge
description: 合意済みの概念、決まり、計算、条件と結果を、業務に関わる人が読んで分かる業務知識にする。「業務知識を書いて」「確定した業務ルールを資料に反映して」と頼まれたときに使う。
---

# 業務知識を書く

**業務知識には、同じ条件なら誰が読んでも同じ結果を導ける決まりを書く。その場しのぎの例外や、担当者の注意に頼る行為は、決まりに数えない。**

業務の当事者が分かる文と図を使う。テストや形式検証の都合で、業務知識の見出しや文は変えない。一つの資料には、ほかの業務の結果を待たずに下せる判断と果たせる約束を書く。

## 業務知識を書くときの五つの立場

- **例外を足す前に、別の判断を同じ言葉で呼んでいないかを疑う。** 依頼にある例外でも、手順 5 で見つけた抜けでも、先に[決まりを作った理由と、当事者が困った理由を並べる](../../internal/document-consistency/references/doubt-the-framing.md)。例外を残すのは、業務を決めた人が、別の理由で選んだと言える時だけである。
- **決まりを書く前に、[その決まりが必要かを確かめる](../../internal/business-modeling/references/rules-for-promises.md)。** 原理原則から[いつも成り立つことを断定し](../../internal/business-modeling/references/business-knowledge.md#2-常に成り立つ条件)、個々の決まりを導く。導けない決まりは、[業務の対象かと根拠を確かめ](../../internal/business-scope/SKILL.md#対象かどうかを四つの順に問う)、答えが出ないまま確定しない。
- **人が気をつければ守れることを、決まりにしない。** プロダクトが確かめて断るか、結果を決められることだけを決まりにする。人に任せることは、だれが何をするかを前提として短く書き、守られるとは約束しない。申し出た本人が変えられる値も、判定の条件にしない。値を変えるだけで満たせるからである。
- **画面もクエリも一つも無いとして、なお意味を持つ決まりだけを書く。** 見せ方を頼まれて迷ったら、変えるとだれかの資格、権利、判定、開示の可否が変わるかで決める。判断の理由には約束、権利、損失を使い、見やすさだけの要望は対象から外して報告する。
- **決まっていない判断は「未決事項」に書く。** [合意と、そこから導ける結果](../../internal/decisions-and-mismatches/references/answer-states.md)だけを書き、残りは業務を決める人に問う。

## 1. 答えを集める

書く前に、業務領域のディレクトリの `README.md` に ``業務領域ID: `<語>` `` の一行があるかを見る。無ければ、[置き場の決まり](../../internal/business-documents/references/business-document-placement.md)に従って先に作る。

合意と根拠を集める。決まりの理由は、業務を決めた人の説明か根拠資料で確かめる。理由を作らず、根拠が無い場合は「未確認」と記して報告で問う。

## 2. 最近の一件から、置く節を選ぶ

[節の選び方](references/choose-sections.md)に従い、最近の一件を始めから終わりまでたどる。[ひな形](assets/templates/business-knowledge.md)の共通の節に加え、必要な節を選ぶ。

## 3. 概念から書く

概念、そのパターン、概念どうしの関係から書く。[答えを分ける違い（本質）](../../internal/business-modeling/references/principles.md#業務の原則が満たす条件)でパターンを分け、[決まりの理由を原理原則までたどる](../../internal/business-modeling/references/principles.md#原理は調べ原則は業務を決める人に問う)。[業務を捉える五つの問い](../../internal/business-modeling/references/business-knowledge.md)に答えながら、ひな形の注記の問いを埋める。図と表は[使い分け](references/notation.md)に従う。

書く前に、選んだ節のうち、結果が間違っていたらいちばん困ると言われた節を基準にする。聞けなければ、先頭に置いた節を基準にする。表の左列から、その節の答えが分かれる所に最も近い例を一つ選び、ほかの例とまとめずに、その例だけを読む。例は書き方だけを示す。例にある決まりを、自分の業務に持ち込まない。

| 自分の業務で、答えが分かれる所 | 例 |
|---|---|
| 操作、計算、値の適用、履行が、それぞれ一つずつあり、決まりが短い。または、下のどれにも近くない | [荷物の預かり](assets/examples/荷物の預かりの業務知識.md) |
| もう起きたことを遅れて記録し、誤りを直す | [ゴールの記録](assets/examples/ゴールの記録の業務知識.md) |
| 時刻や条件がそろうと、操作が無くても決まる | [米の共同購入](assets/examples/米の共同購入の業務知識.md) |
| 何段階も計算し、端数や足りない材料を扱う | [電気代の分担](assets/examples/電気代の分担の業務知識.md) |
| 事実が古いか無ければ「分からない」と判定し、開示してはならないことがある | [避難所の空き](assets/examples/避難所の空きの業務知識.md) |

### どの決まりも、その文だけで分かるように書く

だれの何が、プロダクトが判定するどの条件で、どうなるかを書く。「蔵書には複数の予約を登録できる」ではなく「利用者は、貸出中の本を予約できる。同じ本を、何人でも予約できる」と書く。

- 決まりには理由を一文添える。具体例は混ぜない。いつでも成り立つのか、その例だけの話なのかを見分けられなくなる。
- 「概念とその関係」で決めた名前を、省略も言い換えもしない。
- 決まりは一か所で定め、ほかでは答えを短く書いてリンクする。断る条件は、ひな形の「プロダクトが確かめること」の表に一度だけ書く。

## 4. BDD を書く

業務が返す答えごとに一件置く。成立する操作ごと、断る理由ごと、計算ごと、出来事が起きた順で答えが変わる場面ごとに、[具体例の場面を選び](../../internal/bdd/references/choose-scenarios.md)、[前提、要求や出来事、結果を書き](../../internal/bdd/references/write-steps.md)、見出しに[具体例ごとの ID](../../internal/bdd/references/scenario-ids.md) を付ける。改訂では番号を保つ。業務知識と永続化のどちらで扱うかは、[選んだ場面を置く資料](../../internal/bdd/references/scenario-placement.md)で決める。

## 5. 抜けを探し、検査する

1. [答えの抜けを探す](references/check-completeness.md)。続けて、[決まりのそれぞれが約束か定めにつながるか](../../internal/business-modeling/references/rules-for-promises.md)を確かめる。
2. 書いた決まりに[崩れそうな一件をぶつける](../discover-principles/SKILL.md#一つの往復は本質か原理原則を直して終える)。決まりどおりでも目的を果たせない一件が見つかったら、「ただし」を足さず、本質か原理原則から直す。
3. 業務知識の資料の絶対パスを、[検査](scripts/business_knowledge.py)の `check` に渡す。検査は書式と参照を判定する。業務上の判断の正しさは判定しない。
4. [決まりを伏せ、理由と事例から判断してもらう確認](../../internal/business-modeling/references/derive-without-rule.md)と[書いていない人による確認](../../internal/business-documents/references/fresh-reader-check.md)を行う。[同じ一件で保証を照合し](../../internal/document-consistency/SKILL.md#同じ一件で保証と次の判断の前提を照合する)、[資料の参照方向を確かめ](../../internal/document-boundaries/references/evidence-and-references.md#資料から検証を指さない)、[改訂で確かめたことを報告](../../internal/document-consistency/references/report-confirmation.md)し、業務知識の資料、選んだ節とその理由、残った問いを返す。
