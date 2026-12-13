---
name: set-product-strategy
description: Product North Star、現在地と制約を根拠に、今の課題、資源を集中する方針、一貫した行動と到達点を決める。「この North Star に向かう戦略を立てて」と頼まれたときに使う。
---

# いま資源を寄せる課題と行動を決める

受益者と望む状態が分かる Product North Star、現在地、制約、利用者の決定、参照資料と保存先を受け取る。North Star の不足や食い違いが戦略を変える場合は、該当箇所と必要な判断を返す。North Star に関する判断はその資料の持ち主が扱う。

現在の不利益と長期の方向に進む障壁から、対処する課題を見つける。[現在地の整理](references/product-context.md)は、制約・能力・機会や課題候補を整理するときに読む。[戦略の判断](references/product-strategy.md)を使い、診断が説明する課題、資源を寄せる方針と見送る選択、各行動が方針に寄与する理由をつなげる。

根拠と未決は内部の [`planning-decisions`](../../internal/planning-decisions/SKILL.md) に従う。診断、基本方針、見送る選択、最初の到達状態を変える判断が不足する場合は未決を返す。

[テンプレート](assets/templates/strategy.md)と[見本](assets/examples/strategy.example.md)を使い、一つの戦略資料にする。観測が診断を反証していないか、各行動の効果と資源配分が方針を支えるかを読み返す。保存先を特定できない場合や保存に失敗した場合は理由を返す。保存できた場合は、資料の絶対パス、診断、資源配分、最初の到達点、見直し条件と未決を返す。
