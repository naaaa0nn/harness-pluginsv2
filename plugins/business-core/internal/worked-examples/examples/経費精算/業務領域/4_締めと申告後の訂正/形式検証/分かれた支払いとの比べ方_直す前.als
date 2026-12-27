// 申告した後に支払いが分かれるかまとまっても、事業分が同じなら違いを示さず、事業分が変われば違いを示すか（条件を外したもの）。
// 前提、捨てたもの、性質と決まりの対応は「分かれた支払いとの比べ方.als」と同じである。違うのは、比べる単位だけである。
//
//   alloy exec -f -t none 分かれた支払いとの比べ方_直す前.als
//     → noFalseDifference に反例がある。支払いの番号だけで比べると、分かれただけの支払いが、無くなった支払いと新しい支払いの違いになる。
//     → noFalseDifferenceForward に反例がある。変わった後の支払いへだけたどると、二件がまとまるか組み直された時に、片方の申告した金額だけを、両方のいまの金額と比べる。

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

// 支払いの番号だけで比べる形。
fun unit[p: Payment]: set Payment { p }
pred differs[p: Payment] { #filedOf[unit[p]] != #nowOf[unit[p]] }

// 支払いが分かれるかまとまっただけで、事業分のお金が同じなら、違いは無い。
assert noFalseDifference { FiledShare = NowShare implies no p: Payment | differs[p] }
check noFalseDifference for 5 but 4 Int expect 1

// 申告した支払いから、変わった後の支払いへだけたどる形。
pred differsForward[p: Filed] { #filedOf[p] != #nowOf[p.*became] }
assert noFalseDifferenceForward { FiledShare = NowShare implies no p: Filed | differsForward[p] }
check noFalseDifferenceForward for 5 but 4 Int expect 1
