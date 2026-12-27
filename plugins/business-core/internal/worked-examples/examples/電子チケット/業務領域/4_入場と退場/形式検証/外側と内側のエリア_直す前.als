// 外側と内側のエリア.als の決まりを、一つずつ変える。結果は、検証の記録.md にある。
module areas_nested_before
open util/ordering[Moment] as t

sig Area { outer: set Area }                  // すぐ外側のエリア。無いこともある。一つまでかは shape で決める
abstract sig Kind {}
one sig Enter, Exit extends Kind {}
sig Moment { kind: one Kind, area: one Area } // 一人の、入場か退場の記録。先に起きた順に並ぶ

// 前提（券の種類と入場方法が決める）：エリアの外側をたどって、自分に戻ることは無い。すぐ外側のエリアは一つまでである。
pred noLoop { no a: Area | a in a.^outer }
pred oneOuter { all a: Area | lone a.outer }
pred shape { noLoop and oneOuter }

// m までの記録で、中にいるエリア。reach は、あるエリアの退場で、出たとみなすエリアである。
fun inside[m: Moment, reach: Area -> Area]: set Area {
  { a: Area | some e: m.*(t/prev) | e.kind = Enter and e.area = a and
      no x: e.^(t/next) & m.*(t/prev) | x.kind = Exit and a in x.area.reach }
}
fun insideBefore[m: Moment, reach: Area -> Area]: set Area { { a: Area | some m.(t/prev) and a in inside[m.(t/prev), reach] } }

pred admits[reach: Area -> Area] { all m: Moment | m.kind = Enter implies m.area not in insideBefore[m, reach] and m.area.outer in insideBefore[m, reach] }
pred gate[reach: Area -> Area] { shape and admits[reach] }
pred innerNeedsOuter[reach: Area -> Area] { all m: Moment, a: inside[m, reach] | a.^outer in inside[m, reach] }

// 変えた決まり1：退場したエリアだけを出たとする。外側を出ても、内側にいるままになる。
fun onlyThat: Area -> Area { iden & Area -> Area }
assert OnlyThatArea { gate[onlyThat] implies innerNeedsOuter[onlyThat] }
check OnlyThatArea for 5 but 7 Moment expect 1

// 変えた決まり2：退場したエリアと、すぐ内側だけを出たとする。三段目にいるままになる。
fun nextInner: Area -> Area { onlyThat + ~outer }
assert OnlyNextInner { gate[nextInner] implies innerNeedsOuter[nextInner] }
check OnlyNextInner for 5 but 7 Moment expect 1

// 変えた決まり3：退場は正しく扱うが、入る時に、すぐ外側にいるかを確かめない。
pred gateIgnoringOuter { shape and all m: Moment | m.kind = Enter implies m.area not in insideBefore[m, *(~outer)] }
assert WithoutOuterCheck { gateIgnoringOuter implies innerNeedsOuter[*(~outer)] }
check WithoutOuterCheck for 5 but 7 Moment expect 1

pred othersStay[reach: Area -> Area] { all m: Moment |
  (m.kind = Exit implies insideBefore[m, reach] - m.area.*(~outer) in inside[m, reach]) and (m.kind = Enter implies m.area in inside[m, reach]) }

// 変えた決まり4：内側を出たら、つながるすべてのエリアを出たとする。外側の中にいる人が、外にいる記録になる。
fun wholeNest: Area -> Area { *(outer + ~outer) }
assert ExitReachesOut { gate[wholeNest] implies innerNeedsOuter[wholeNest] }
check ExitReachesOut for 5 but 7 Moment expect 0
assert ExitReachesOutOthersStay { gate[wholeNest] implies othersStay[wholeNest] }
check ExitReachesOutOthersStay for 5 but 7 Moment expect 1

// 変えた決まり5：一度でも出たエリアは、入り直しても、外にいるとする。
fun everLeft[m: Moment]: set Area { { a: Area | (some e: m.*(t/prev) | e.kind = Enter and e.area = a) and no x: m.*(t/prev) | x.kind = Exit and a in x.area.*(~outer) } }
pred gateEverLeft { shape and all m: Moment | m.kind = Enter implies (some m.(t/prev) implies m.area not in everLeft[m.(t/prev)] and m.area.outer in everLeft[m.(t/prev)] else no m.area.outer) }
assert ReentryNotSeen { gateEverLeft implies all m: Moment | m.kind = Enter implies m.area in everLeft[m] }
check ReentryNotSeen for 5 but 7 Moment expect 1

// 変えた決まり6：もう中にいる人も、入れる。
pred gateIgnoringInside { shape and all m: Moment | m.kind = Enter implies m.area.outer in insideBefore[m, *(~outer)] }
assert WithoutInsideCheck { gateIgnoringInside implies innerNeedsOuter[*(~outer)] and othersStay[*(~outer)] }
check WithoutInsideCheck for 5 but 7 Moment expect 0

// 変えた決まり7：外側をたどると、自分に戻る並びも許す。その並びのエリアには、だれも入れないので、違反は起きない。
assert WithLoop { oneOuter and admits[*(~outer)] implies innerNeedsOuter[*(~outer)] and othersStay[*(~outer)] }
check WithLoop for 5 but 7 Moment expect 0
assert LoopNeverEntered { oneOuter and admits[*(~outer)] implies no m: Moment | m.kind = Enter and m.area in m.area.^outer }
check LoopNeverEntered for 5 but 7 Moment expect 0

// 変えた決まり8：すぐ外側が二つあり、どちらか一つに入っていれば入れる。
pred gateAnyOuter { noLoop and all m: Moment | m.kind = Enter implies m.area not in insideBefore[m, *(~outer)] and (some m.area.outer implies some m.area.outer & insideBefore[m, *(~outer)]) }
assert AnyOfTwoOuters { gateAnyOuter implies innerNeedsOuter[*(~outer)] }
check AnyOfTwoOuters for 5 but 7 Moment expect 1
