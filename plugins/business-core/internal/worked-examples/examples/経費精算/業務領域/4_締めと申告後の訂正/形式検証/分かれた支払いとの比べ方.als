// 申告した後に支払いが分かれるかまとまっても、事業分が同じなら違いを示さず、事業分が変われば違いを示すか（直した後）。
// 確かめる決まりと、性質の名前：
//   業務知識 導出「比べる単位」             noFalseDifference
//   業務知識 導出「申告した内容との違い」   changeIsShown、untouchedIsShown
//
// 捨てたもの：年、返金、家事按分。どれも、支払いのつながりとは別に、番号か月で比べる。
// お金は五つ、支払いは前後を合わせて五つまでとした。
//
//   alloy exec -f -t none 分かれた支払いとの比べ方.als
//     → すべて期待どおり。三つの性質に反例は無い。二つに分かれる、まとまる、二件が別の二件に組み直される例がある。

sig Yen {}                 // 払ったお金を、小さく分けた一つ分
sig Payment {
  yen: some Yen,           // その支払いのお金
  became: set Payment        // 分かれるかまとまって、変わった後の支払い。いまある支払いには無い
}
// 申告に使った締めた内容に、写した支払い。申告の後に分かれたりまとまったりして、いまは無いものもある。
sig Filed in Payment {}
sig FiledShare in Yen {}   // 申告した時に、事業分だったお金
sig NowShare in Yen {}     // いま、事業分であるお金

fun live: set Payment { { p: Payment | no p.became } }

// 前提：支払いが分かれてもまとまっても、払ったお金は増えも減りもせず、どのお金も、いまある支払いのちょうど一つに入る。
fact {
  no p: Payment | p in p.^became
  all p: Payment, q: p.became | some p.yen & q.yen
  all p: Payment | some p.became implies p.yen in p.became.yen
  all q: Payment | some became.q implies q.yen in became.q.yen
  all p: Payment, y: p.yen | lone q: p.became | y in q.yen
  all q: Payment, y: q.yen | lone p: became.q | y in p.yen
  all y: Yen | one p: live | y in p.yen
  // 申告した時の支払いも、同じお金を二度含まない。後から知らされた支払いは、申告には無い。
  all y: Yen | lone p: Filed | y in p.yen
  FiledShare in Filed.yen
  // どの支払いも、初めから終わりまでお金の道が一本である。
  all y: Yen | let ps = yen.y | all disj p, q: ps | q in p.^(became & (ps -> ps)) or p in q.^(became & (ps -> ps))
}

fun filedOf[ps: set Payment]: set Yen { (ps & Filed).yen & FiledShare }
fun nowOf[ps: set Payment]: set Yen { (ps & live).yen & NowShare }

// 前後のつながりを、どちらの向きにもたどって行き着く支払いを、一つの単位とする。
fun unit[p: Payment]: set Payment { p.*(became + ~became) }
pred differs[p: Payment] { #filedOf[unit[p]] != #nowOf[unit[p]] }

// 支払いが分かれるかまとまっただけで、事業分のお金が同じなら、違いは無い。
assert noFalseDifference { FiledShare = NowShare implies no p: Payment | differs[p] }
check noFalseDifference for 5 but 4 Int expect 0
// 事業分の合計が変われば、どこかの単位に違いがある。
assert changeIsShown { #FiledShare != #NowShare implies some p: Payment | differs[p] }
check changeIsShown for 5 but 4 Int expect 0
// 分かれてもまとまってもいない支払いは、ほかの支払いの違いと打ち消し合わず、それだけで違いになる。
assert untouchedIsShown { all p: Filed & live | (no became.p and #(p.yen & FiledShare) != #(p.yen & NowShare)) implies differs[p] }
check untouchedIsShown for 5 but 4 Int expect 0

// 一件が二件に分かれ、事業分は同じである（BDD-YEAR-CLOSING-031）。
run split { some p: Filed | #p.became = 2 and some FiledShare and FiledShare = NowShare } for 5 but 4 Int expect 1
// 二件が一件にまとまる。
run merged { some p: live | #(became.p & Filed) = 2 and FiledShare = NowShare and #FiledShare > 1 } for 5 but 4 Int expect 1
// 二件が、別の二件に組み直される。
run regrouped { some disj p, q: Filed | #(p.became & q.became) = 1 and #(p.became + q.became) = 2 and FiledShare = NowShare and #FiledShare > 1 } for 5 but 4 Int expect 1
// 分かれた後に、事業分も変わる。
run splitAndChanged { some p: Filed | #p.became = 2 and differs[p] } for 5 but 4 Int expect 1
