// エリアが何段重なっていても、枝分かれしていても、記録の上で、内側にいる人が外側のすべてのエリアにもいるか（直した後）。
// 確かめる決まりと、性質の名前（どれも入場と退場の業務知識）：
//   状態不変条件2「内側のエリアにいる人は、外側のエリアにもいる」、導出「いま中にいるか」「すぐ外側に入っているか」
//       InnerNeedsOuter
//
// 違反するかは、エリアの並び方と、退場がどのエリアまで及ぶかの組み合わせで決まるので、並び方を選ばずにすべて試す。
// すべてのエリアの入場と退場を、同じ記録で知る場合（オンライン入場のエリアどうし）である。
// 捨てたもの：回数、認証手段、記録の遅れと欠け（「エリアと退場.qnt」で調べる）。退場は、中にいないエリアのものも許す。
// エリアは5つまで、記録は7件である。どの時点でも調べるので、7件より短い記録も含む。
//
//   alloy exec -f -t none 外側と内側のエリア.als → check に反例が無く、三つの run に例がある
module areas_nested
open util/ordering[Moment] as t

sig Area { outer: lone Area }                 // すぐ外側のエリア。無いこともある
abstract sig Kind {}
one sig Enter, Exit extends Kind {}
sig Moment { kind: one Kind, area: one Area } // 一人の、入場か退場の記録。先に起きた順に並ぶ

// 前提：エリアの外側をたどって、自分に戻ることは無い（券の種類と入場方法が決める）。
fact noLoop { no a: Area | a in a.^outer }

// m までの記録で、中にいるエリア。reach は、あるエリアの退場で、出たとみなすエリアである。
fun inside[m: Moment, reach: Area -> Area]: set Area {
  { a: Area | some e: m.*(t/prev) | e.kind = Enter and e.area = a and
      no x: e.^(t/next) & m.*(t/prev) | x.kind = Exit and a in x.area.reach }
}
fun insideBefore[m: Moment, reach: Area -> Area]: set Area { { a: Area | some m.(t/prev) and a in inside[m.(t/prev), reach] } }

// その退場のエリアと、何段でもその内側にあるすべてのエリアを、出たとする。
fun allInner: Area -> Area { *(~outer) }
// 記録では外にいて、外側があれば、すぐ外側にいる時だけ入れる。その先の外側は確かめない。
pred gate { all m: Moment | m.kind = Enter implies m.area not in insideBefore[m, allInner] and m.area.outer in insideBefore[m, allInner] }

assert InnerNeedsOuter { gate implies all m: Moment, a: inside[m, allInner] | a.^outer in inside[m, allInner] }
check InnerNeedsOuter for 5 but 7 Moment expect 0

// 前件に届く例。四段の内側まで入り、いちばん外側の退場一件で、すべての外に出る。
pred deepExit { gate and some m: Moment, a: Area | #a.^outer = 3 and a in insideBefore[m, allInner] and m.kind = Exit and no m.area.outer and no inside[m, allInner] }
run deepExit for 5 but 7 Moment expect 1
// 一つのエリアの内側に二つのエリアがあり、片方を出ても、もう片方の中にはいる。
pred branch { gate and some m: Moment, disj b, c: Area | some b.outer and b.outer = c.outer and b + c in insideBefore[m, allInner] and m.kind = Exit and m.area = b and c + c.outer in inside[m, allInner] }
run branch for 5 but 7 Moment expect 1
// 内側の退場が無くても、外側を出れば、もう一度両方に入れる（BDD-GATE-ADMISSION-015）。
pred enterAgain { gate and some a: Area, disj m, n: Moment | some a.outer and m.kind = Enter and n.kind = Enter and m.area = a and n.area = a and no x: Moment | x.kind = Exit and x.area = a }
run enterAgain for 5 but 7 Moment expect 1
