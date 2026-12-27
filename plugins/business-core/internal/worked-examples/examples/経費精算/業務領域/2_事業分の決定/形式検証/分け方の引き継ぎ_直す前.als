// 支払いがどうまとまっても分かれても、前の分け方を引き継ぐかの答えが一つに決まるか（条件を外したもの）。
// 確かめる決まり、性質、捨てたものは「分け方の引き継ぎ.als」と同じである。引き継ぐ条件を変えた形を並べる。
//
//   alloy exec -f -t none 分け方の引き継ぎ_直す前.als
//     → 四つとも反例が出る。

sig Split { total: one Int }
sig Payment { yen: one Int, own: lone Split, inherited: lone Split }
sig Regroup { olds: some Payment, news: some Payment }

abstract sig Answer {}
one sig Inherit, DecideAgain extends Answer {}

fact amounts { all p: Payment | p.yen >= 1 and p.yen <= 3
  all s: Split | s.total >= 1 and s.total <= 3 }
// 一つの支払いは、一度だけ生まれ、一度だけ別の支払いに変わる。たどっても、自分に戻らない。
fact onceEach { all p: Payment | lone olds.p and lone news.p }
fact noReturn { no p: Payment | p in p.^(~news.olds) }
// 槙野が決めた分け方の合計は、その支払いの金額に等しい（状態不変条件1）。
fact ownFits { all p: Payment | all s: p.own | s.total = p.yen }

// ある支払いの、いまの分け方。槙野が決めたものがあればそれを、無ければ引き継いだものを使う。
fun held[p: Payment]: set Split { some p.own implies p.own else p.inherited }
fun heldBefore[g: Regroup]: set Split { { s: Split | some p: g.olds | s in held[p] } }

// 案1：「分かれた支払いは決め直す」「違う分け方の二件がまとまれば決め直す」「同じ分け方の二件がまとまれば引き継ぐ」と、場面ごとに決める。
pred splits[g: Regroup] { #g.news > 1 }
pred merges[g: Regroup] { #g.olds > 1 and all q: g.olds | some held[q] }
fun answersByScene[g: Regroup]: set Answer {
  { a: Answer | (a = DecideAgain and (splits[g] or (merges[g] and #heldBefore[g] > 1))) or (a = Inherit and merges[g] and one heldBefore[g]) }
}
// 同じ分け方の二件が別の二件に組み直されると、答えが二つになる。
assert atMostOneAnswerByScene { all g: Regroup | lone answersByScene[g] }
// 片方だけを決めてあった二件がまとまると、答えが無い。
assert someAnswerByScene { all g: Regroup | some answersByScene[g] }

// 案2：前の支払いのどれか一つの分け方を引き継ぐ。
pred followAny {
  all p: Payment | no news.p implies no p.inherited
  all g: Regroup, p: g.news | (one g.news and some heldBefore[g]) implies (one p.inherited and p.inherited in heldBefore[g]) else no p.inherited
}
// 違う分け方の一方が、決め直されずに消える。
assert nothingDroppedIfAny { followAny implies all g: Regroup, p: g.news | some p.inherited implies all q: g.olds | held[q] in p.inherited }

// 案3：分け方が一種類なら、金額が変わっていても引き継ぐ。
pred followWithoutTotal {
  all p: Payment | no news.p implies no p.inherited
  all g: Regroup, p: g.news | p.inherited = ((one g.news and one heldBefore[g]) implies heldBefore[g] else none)
}
assert inheritedFitsWithoutTotal { followWithoutTotal implies all p: Payment | all s: p.inherited | s.total = p.yen }

check atMostOneAnswerByScene for 5 but 3 Regroup, 4 Int expect 1
check someAnswerByScene for 5 but 3 Regroup, 4 Int expect 1
check nothingDroppedIfAny for 5 but 3 Regroup, 4 Int expect 1
check inheritedFitsWithoutTotal for 5 but 3 Regroup, 4 Int expect 1
