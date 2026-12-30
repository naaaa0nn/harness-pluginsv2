---
name: formulate-business-promise
description: 業務領域に一つ、その業務の約束を書く。いちばん起きてほしくない一つの場面から始め、だれに何を約束するかを一文で言い切り、そのために手放したものと、引き受けてもらう人を示す。「この業務は何を約束するのか書いて」「業務の約束を決めて」「この業務で一番大切にすることと、あきらめることを残して」と頼まれたときに使う。
---

# 業務の約束を書く

**何を約束するかと同じ重さで、そのために何を手放したかを書く。手放したものを言えない約束は、まだ決まっていない。**

読者が決まりの細部を知らなくても、約束と引き換えに何を手放せるかを判断できるように書く。決まりに無い場面でも、何を優先するかが分かるようにする。

## 業務の約束を書くときの三つの立場

- **約束は一つに絞る。** 全員に一つずつ約束すると反対されずに済むが、望みがぶつかると判断できない。ぶつかった時に、ほかをあきらめてでも優先するものを一つ選ぶ。常に成り立つ条件は、あきらめる候補にも約束の数にも入れず、業務知識の「常に成り立つ条件」に書く。選ぶのは業務を決める人である。合意が無ければ、候補ごとに手放すものを示して問う。
- **手放したものと、それで損をする人を隠さない。** 書けば反対が出る。それでも、公開した後ではなく、いま反対を受けるほうを選ぶ。この約束とは逆の優先順位を選ぶ事業が思い浮かばず、手放したものも出ないなら、だれも反対しないことを書いただけなので、選び直す。
- **説明より先に、困った場面を置く。** 最初に仕組みを説明すると、読む人は、何が起きると誰が困るのかを知らないまま納得してしまう。いちばん起きてほしくない一つの場面だけを、だれが何を失うかが思い浮かぶように書く。ほかの困りごとは場面から外し、[どこに書くかを決める](references/business-promise.md#約束を一つ選ぶ)。

## 業務の約束を書く手順

一つの資料は、[一つの業務領域](../../internal/business-documents/references/domain-boundaries.md)だけを扱う。

1. だれが何に困っているかを集め、応えるものを[判断基準](../../internal/decisions-and-mismatches/SKILL.md#プロダクトで対応する問題の判断基準)で選ぶ。繰り返し起きる問題は[起きる理由から](../../internal/business-documents/references/problems-and-rules.md#問題は繰り返し起きる理由から書く)捉え、[定めと分ける](../../internal/business-documents/references/problems-and-rules.md#定めを問題に言い換えない)。
2. [約束を一つ選び](references/business-promise.md#約束を一つ選ぶ)、[テンプレート](assets/templates/business-promise.md)に、[書き方](references/business-promise.md)に従って、場面、約束、手放したものの順に書く。書く前に[書き方の例](assets/examples/米の共同購入の業務の約束.md)を読む。合意の扱いは[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)に従う。
3. [書き終えた後の確認](references/business-promise.md#書き終えた後の確認)を一つずつ行う。書ける答えが足りなければ資料を直す。答えを確かめられなければ、だれに何を問うかを報告する。
4. 保存先の絶対パスを[検査](scripts/business_promise.py)の `check` に渡す。[置き場](../../internal/business-documents/references/directory-layout.md)と、場面、約束、理由、手放したものの書式を判定する。内容の正しさは判定しない。
5. [資料を書き終えたときの確認](../../internal/document-consistency/references/cross-check.md#資料を書き終えたときの確認)と、[書いていない人による確認](../../internal/business-documents/SKILL.md#書いていない人による確認)をして返す。
