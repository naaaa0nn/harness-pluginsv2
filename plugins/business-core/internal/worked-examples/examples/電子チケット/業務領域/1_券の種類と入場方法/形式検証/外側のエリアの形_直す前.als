// どんなエリアの並びでも、輪になる変更と、別のイベントのエリアを外側にする変更を拒めるか（直す前）。
// 確かめる決まり、性質、捨てたものは「外側のエリアの形.als」と同じである。認める条件から、一つずつ外した形を並べる。
//
//   alloy exec -f -t none 外側のエリアの形_直す前.als
//     → 二つとも反例が出る。案1では三つ以上のエリアが輪になり、案2では別のイベントのエリアが外側になる。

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
// 案1：新しい外側と、そのすぐ外側だけを見て、その先をたどらない。
pred acceptedNextOnly { sameEvent and Change.target not in Change.to + Change.to.outer }
// 案2：輪にならないことだけを見て、イベントを見ない。
pred acceptedAnyEvent { noReturn }

assert noLoopIfNextOnly { acceptedNextOnly implies no a: Area | a in a.^changed }
assert sameEventIfAnyEvent { acceptedAnyEvent implies all a: Area | a.changed.event in a.event }
check noLoopIfNextOnly for 5 but 2 Event expect 1
check sameEventIfAnyEvent for 5 but 2 Event expect 1
