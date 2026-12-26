// エリアが何段重なっていても、枝分かれしていても、記録の上で、内側にいる人が外側のすべてのエリアにもいるか（直す前）。
// 並び方、数、捨てたものは「外側と内側のエリア.als」と同じである。退場が及ぶ範囲と、入る時の確かめ方だけが違う三つの案を並べる。
// どれも、状態不変条件2「内側のエリアにいる人は、外側のエリアにもいる」を取り違えた形である。
//
//   alloy exec -f -t none 外側と内側のエリア_直す前.als → 三つの check のすべてに反例がある
module areas_nested_before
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

pred gate[reach: Area -> Area] { all m: Moment | m.kind = Enter implies m.area not in insideBefore[m, reach] and m.area.outer in insideBefore[m, reach] }
pred innerNeedsOuter[reach: Area -> Area] { all m: Moment, a: inside[m, reach] | a.^outer in inside[m, reach] }

// 案1：退場したエリアだけを出たとする。外側を出ても、内側にいるままになる。
fun onlyThat: Area -> Area { iden & Area -> Area }
assert OnlyThatArea { gate[onlyThat] implies innerNeedsOuter[onlyThat] }
check OnlyThatArea for 5 but 7 Moment expect 1

// 案2：退場したエリアと、すぐ内側だけを出たとする。三段目にいるままになる。
fun nextInner: Area -> Area { onlyThat + ~outer }
assert OnlyNextInner { gate[nextInner] implies innerNeedsOuter[nextInner] }
check OnlyNextInner for 5 but 7 Moment expect 1

// 案3：退場は正しく扱うが、入る時に、すぐ外側にいるかを確かめない。
pred gateIgnoringOuter { all m: Moment | m.kind = Enter implies m.area not in insideBefore[m, *(~outer)] }
assert WithoutOuterCheck { gateIgnoringOuter implies innerNeedsOuter[*(~outer)] }
check WithoutOuterCheck for 5 but 7 Moment expect 1
