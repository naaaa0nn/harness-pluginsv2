// 外側のエリアの形.als の決まりを、一つずつ変える。結果は、検証の記録.md にある。

sig Event {}
sig Area { event: one Event, outer: lone Area }
// 変更の前は、状態不変条件4が成り立っている。
fact validBeforeChange { all a: Area | a not in a.^outer and a.outer.event in a.event }

// 一件の変更。to が空なら、外側を無しにする。
one sig Change { target: one Area, to: lone Area }
// 変更した後の、外側のエリア。
fun changed: Area -> Area { (outer - (Change.target <: outer)) + (Change.target -> Change.to) }

pred sameEvent { Change.to.event in Change.target.event }
pred noReturn { Change.target not in Change.to.*outer }
// 新しい外側と、そのすぐ外側だけを見て、その先をたどらない。
pred acceptedNextOnly { sameEvent and Change.target not in Change.to + Change.to.outer }
// 輪にならないことだけを見て、イベントを見ない。
pred acceptedAnyEvent { noReturn }

assert noLoopIfNextOnly { acceptedNextOnly implies no a: Area | a in a.^changed }
assert sameEventIfAnyEvent { acceptedAnyEvent implies all a: Area | a.changed.event in a.event }
check noLoopIfNextOnly for 5 but 2 Event expect 1
check sameEventIfAnyEvent for 5 but 2 Event expect 1
