---
name: formulate-business-purpose
description: 業務領域に一つ、その業務の目的を書く。だれがどんな場面で困り、この業務でだれの何が変わり、望みがぶつかるときに何を選んでだれが引き受けるかを、業務を知らない人にも分かるようにする。「この業務が何のためにあるか書いて」「業務の目的を決めて」「なぜこの決まりにしたのかを残して」と頼まれたときに使う。
---

# 業務の目的を書く

**初めて読む人が、困る場面を思い浮かべ、この業務で何が変わり、何を選んで何を引き受けたのかを言えるようにする。** 決まりの細部を読まない人も、この一枚を読めば「その選択でよい」「そこは引き受けられない」と答えられる。

**一つの資料は、一つの業務領域を扱う。** 対象が一つの業務領域に収まるかは[業務領域の境界](../../internal/business-documents/references/domain-boundaries.md)で確かめる。

## 書く順

1. 何に困っているかを集め、この業務で応えるものを[判断基準](../../internal/decisions-and-mismatches/SKILL.md#プロダクトで対応する問題の判断基準)で選ぶ。繰り返し起きる問題は[本質から](../../internal/business-documents/references/business-purpose.md#問題は本質から書く)捉え、[変えられない取り決めと分ける](../../internal/business-documents/references/business-purpose.md#定めを問題に言い換えない)。
2. [テンプレート](assets/templates/business-purpose.md)に、[節ごとの書き方](references/business-purpose.md)に従って書く。固定の節は[残し方](../../internal/document-consistency/references/fixed-sections.md)に従ってすべて残し、追加の節は当てはまるものだけを置く。
3. [書き終えた後の確認](references/business-purpose.md#書き終えた後の確認)を一つずつ行い、足りなければ資料の中身を直す。確認の結果は資料に書かず、報告で返す。

合意や、そこから導いた答えの扱いは[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)に従う。書き方に迷ったら[見本一覧](assets/examples/README.md)から近いものを読む。業務の中身は、見本からではなく、対象の業務の合意から決める。

## 完了条件

- 困る場面が、答えや仕組みの説明より先にあり、だれが何を失うかを思い浮かべられる。
- 選んだことのそれぞれに、ぶつかる望み、選んだ理由、引き受ける人がある。
- 条件、値、記録の仕組みを書いていない。
- [書き終えた後の確認](references/business-purpose.md#書き終えた後の確認)の八つに答えられる。答えられないものは、だれに何を問うかを添えて返す。

保存先の絶対パスを [業務の目的の検査](scripts/business_purpose.py) の `check` に渡し、[業務領域ID を宣言したディレクトリ](../../internal/business-documents/references/directory-layout.md)に置かれていることと、表題の下の説明と固定の節が抜けていないことを検査する。中身が正しいかは検査では分からない。[資料を書き終えたときの確認](../../internal/document-consistency/references/cross-check.md#資料を書き終えたときの確認)をして返す。
