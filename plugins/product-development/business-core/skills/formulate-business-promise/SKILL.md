---
name: formulate-business-promise
description: 業務領域に一つ、その業務の約束を書く。いちばん起きてほしくない一つの場面から始め、だれに何を約束するかを一文で断定し、そのために手放したものと、引き受けてもらう人を示す。「この業務は何を約束するのか書いて」「業務の約束を決めて」「この業務で一番大切にすることと、あきらめることを残して」と頼まれたときに使う。
---

# 業務の約束を書く

**何を約束するかと同じ重さで、そのために何を手放したかを書く。手放したものを言えない約束は、まだ決まっていない。**

決まりに無い場面でも、読者が何を優先し、何を諦めるかを判断できるように書く。

## 業務の約束を書くときの三つの立場

- **約束は一つに絞る。** 利害がぶつかったときに最優先する約束を、業務を決める人が選ぶ。合意が無ければ、書き手は候補ごとに諦める利益を示して選んでもらう。常に成り立つ条件は、諦める候補にも約束の数にも入れず、業務知識の「常に成り立つ条件」に書く。
- **諦める利益と、損を引き受ける人を書き、公開の前に[反対を受ける](#業務の約束を書く手順)。** 逆の優先順位を選ぶ事業も、諦める利益も思い浮かばないなら、誰も反対しない方針を書いただけなので、約束を選び直す。
- **説明より先に、困った場面を置く。** 最初に仕組みを説明すると、読む人は、何が起きると誰が困るのかを知らないまま納得してしまう。いちばん起きてほしくない一つの場面だけを、だれが何を失うかが思い浮かぶように書く。ほかの困りごとは場面から外し、[どこに書くかを決める](references/write-business-promise.md#約束のために手放したもの)。

## 業務の約束を書く手順

一つの資料は、[一つの業務領域](../../internal/business-modeling/references/domain-boundaries.md)だけを扱う。書く前に、業務領域のディレクトリの `README.md` に ``業務領域ID: `<語>` `` の一行があるかを見る。無ければ、[置き場の決まり](../../internal/business-documents/references/business-document-placement.md)に従って先に作る。

1. だれが何に困っているかを集め、応えるものを[業務の対象の選び方](../../internal/business-scope/SKILL.md)に従って選ぶ。繰り返し起きる問題は[起きる理由から](../../internal/business-modeling/references/problems-and-obligations.md#問題は繰り返し起きる理由から書く)捉え、業務を決める人が単独では変えられない取り決めである[定め](../../internal/business-modeling/references/problems-and-obligations.md#定めを問題に言い換えない)と区別する。
2. [約束を一つ選び](references/choose-business-promise.md)、[テンプレート](assets/templates/business-promise.md)に、[書き方](references/write-business-promise.md)に従って、場面、約束、手放したものの順に書く。書く前に[書き方の例](assets/examples/米の共同購入の業務の約束.md)を読む。合意の扱いは[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)に従う。
3. [書き終えた後の確認](references/write-business-promise.md#書き終えた後の確認)を一つずつ行う。約束を選ぶ場合は[選んだ約束の確認](references/choose-business-promise.md#選んだ約束の確認)も行う。確かめた判断が資料に足りなければ追記する。判断自体を確かめられなければ、誰に何を問うかを報告する。
4. 業務の約束を保存したファイルの絶対パスを[検査](scripts/business_promise.py)の `check` に渡す。検査は、[保存先の規約](../../internal/business-documents/references/business-document-placement.md)と、場面、約束、理由、手放したものの書式に資料が従っているかを判定する。内容の正しさは判定しない。
5. 約束に[崩れそうな一件をぶつける](../discover-principles/SKILL.md#一つの往復は本質か原理原則を直して終える)。約束を守ると受け入れにくい結果になる場面を探し、崩れたら約束の選び方から直す。
6. [書いていない人による確認](../../internal/business-documents/references/fresh-reader-check.md)を行う。[同じ一件で保証を照合し](../../internal/document-consistency/SKILL.md#同じ一件で保証と次の判断の前提を照合する)、[資料の参照方向を確かめ](../../internal/document-boundaries/references/evidence-and-references.md#資料から検証を指さない)、[改訂で確かめたことを報告](../../internal/document-consistency/references/report-confirmation.md)する。
7. 公開の前に、損を引き受ける人へ、約束、手放したもの、その人の負担を見せ、引き受けられない理由があるかを聞く。反対が出たら、理由を添えて業務を決める人に渡し、約束を保つか選び直すかを決めてもらう。聞けていなければ、未確認と報告する。
