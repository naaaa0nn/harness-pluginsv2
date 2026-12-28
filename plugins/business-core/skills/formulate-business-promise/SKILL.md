---
name: formulate-business-promise
description: 業務領域に一つ、その業務の約束を書く。いちばん起きてほしくない一つの場面から始め、だれに何を約束するかを一文で言い切り、そのために手放したものと、引き受けてもらう人を示す。「この業務は何を約束するのか書いて」「業務の約束を決めて」「この業務で一番大切にすることと、あきらめることを残して」と頼まれたときに使う。
---

# 業務の約束を書く

**業務の人も作り手も、読んで「それは嫌だ」「そうしたい」と感じ、決まりに書かれていない場面でも、何を大切にして決めればよいかが分かるようにする。** 決まりの細部を読まない人も、この一枚を読めば「その約束でよい」「それは手放せない」と答えられる。

**一つの資料は、一つの業務領域を扱い、約束を一つだけ書く。** 対象が一つの業務領域に収まるかは[業務領域の境界](../../internal/business-documents/references/domain-boundaries.md)で確かめる。

## 書く順

1. だれが何に困っているかを集め、この業務で応えるものを[判断基準](../../internal/decisions-and-mismatches/SKILL.md#プロダクトで対応する問題の判断基準)で選ぶ。繰り返し起きる問題は[本質から](../../internal/business-documents/references/problems-and-rules.md#問題は本質から書く)捉え、[変えられない取り決めと分ける](../../internal/business-documents/references/problems-and-rules.md#定めを問題に言い換えない)。
2. [約束を一つ選ぶ](references/business-promise.md#約束を一つ選ぶ)。何を一番に置くかは、業務を決める人が選ぶ。合意が無ければ、候補と、それぞれで手放すものを並べて問う。
3. [テンプレート](assets/templates/business-promise.md)に、[書き方](references/business-promise.md)に従って、場面、約束、手放したものの順に書く。
4. [書き終えた後の確認](references/business-promise.md#書き終えた後の確認)を一つずつ行い、足りなければ資料の中身を直す。確認の結果は資料に書かず、報告で返す。

合意や、そこから導いた答えの扱いは[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)に従う。書き方に迷ったら[見本一覧](assets/examples/README.md)から近いものを読む。業務の中身は、見本からではなく、対象の業務の合意から決める。

## 完了条件

- 場面が、約束や仕組みの説明より先にあり、だれが何を失うかを思い浮かべられる。
- 約束が一つだけあり、だれに何を約束するかを言い切っている。
- 手放したもののそれぞれに、理由がある。だれかに引き受けてもらうなら、その人を書いている。
- 業務知識の主な決まりを、約束と手放したものから導ける。
- [書き終えた後の確認](references/business-promise.md#書き終えた後の確認)のすべてに答えられる。答えられないものは、だれに何を問うかを添えて返す。

保存先の絶対パスを [業務の約束の検査](scripts/business_promise.py) の `check` に渡す。[業務領域ID を宣言したディレクトリ](../../internal/business-documents/references/directory-layout.md)に置かれていること、約束の一文が一つだけあり、その前に場面、後に理由があること、手放したものと理由がそろっていることを検査する。中身が正しいかは検査では分からない。[資料を書き終えたときの確認](../../internal/document-consistency/references/cross-check.md#資料を書き終えたときの確認)と、[書いていない人による確認](../../internal/business-documents/SKILL.md#書いていない人による確認)をして返す。
