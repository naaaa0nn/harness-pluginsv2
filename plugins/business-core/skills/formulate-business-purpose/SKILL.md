---
name: formulate-business-purpose
description: 業務領域に一つ、業務知識の決まりを導くための業務の目的を定式化する。何をする業務か、放っておくと何が起きるか、何が成り立ち続けるか、何を決めて何を委ねるかを定める。「この業務が何のためにあるか書いて」「業務の目的を決めて」「業務知識の範囲を決めて」と頼まれたときに使う。
---

# 業務の目的を書く

**読み手が、何をする業務かを知り、放っておくと起きる問題から、目的が要る理由をたどれるようにする。** 業務知識の各決まりは、この資料の目的の少なくとも一つを根拠にする。

何をする業務か、目的、責任と業務知識の範囲、値が選択か導出かは[業務の目的と責任の範囲](references/business-purpose.md)で確かめる。繰り返し起きる問題と、従うべき定めを分けるときは[問題](../../internal/business-documents/references/business-purpose.md#問題は本質から書く)と[定め](../../internal/business-documents/references/business-purpose.md#定めを問題に言い換えない)の区別に従う。

**一つの資料は、一つの業務領域を扱う。** 対象が一つの業務領域に収まるかは[業務領域の境界](../../internal/business-documents/references/domain-boundaries.md)で確かめる。

合意やそこから導いた答えは[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)に従って読み、[テンプレート](assets/templates/business-purpose.md)の節に書く。[見本一覧](assets/examples/README.md)から、同じ判断を確かめられる見本を選ぶ。業務の内容は対象業務の合意から決める。

## 完了条件

- **何をする業務かが、最初の一文で分かり、業務を営むだけで起きることが、問題にも目的にも入っていない。** 目的の主語は、人か世界である。
- **問題の見出しと最初の段落から人名、日付、金額を消しても、なぜ起きるかが分かる。** 問題を防ぐ決まりが生む問題も探した。
- **業務をやめる案と、すべて禁じる案を、どれかの目的で退けられる。**
- 問題と定めのそれぞれに、応える目的がある。無いまま残すなら、誰がその不都合を引き受けるかを優先に書いた。
- 目的ごとに、導ける決まりと、退けられる案を一つずつ挙げられる。
- 定めごとに、どの箇所が何を要求しているかを示した。示せない定めは要照合にした。

業務知識の資料と照合するときは、[双方向のトレーサビリティ](../../internal/business-documents/references/business-purpose.md#双方向のトレーサビリティを保つ)の条件に従い、目的と決まりが互いにたどれるかを確かめる。

保存先の絶対パスを [業務の目的の検査](scripts/business_purpose.py) の `check` に渡し、[業務領域ID を宣言したディレクトリ](../../internal/business-documents/references/directory-layout.md)に置かれていることと、固定節が抜けていないことを検査する。[資料を書き終えたときの確認](../../internal/document-consistency/references/cross-check.md#資料を書き終えたときの確認)をして返す。
