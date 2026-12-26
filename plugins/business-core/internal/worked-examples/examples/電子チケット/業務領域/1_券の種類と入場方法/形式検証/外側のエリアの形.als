// どんなエリアの並びでも、輪になる変更と、別のイベントのエリアを外側にする変更だけを拒めるか（直した後）。
// 確かめる決まりと性質：
//   入場方法の業務知識「状態不変条件4」、BDD-EVENT-SETTINGS-010 → acceptedChangeMakesNoLoop
//   入場方法の業務知識「状態不変条件4」、BDD-EVENT-SETTINGS-011 → outerInSameEvent
//   永続化の「拒まないこと」（同じ外側を持つエリア、何段も重なったエリア）→ rejectedOnlyWhenBroken
//
// 決まりに合うエリアの並びから、一つのエリアの外側を変える。一件の変更の前と後だけを調べる。
// どのエリアにも外側の無い並びは、決まりに合う。そこから一件ずつ変えても決まりに合い続けることを、この一件の検査が支える。
// 二件の変更の重なりは「外側のエリアの重なり.qnt」で調べる。
//
//   alloy exec -f -t none 外側のエリアの形.als
//     → すべて期待どおり。反例は無い。外側の無い並びからの変更と、三段に重なる変更が通り、三つのエリアの輪と、別のイベントのエリアが拒まれる例がある。

sig Event {}
sig Area { event: one Event, outer: lone Area }
// 変更の前は、状態不変条件4が成り立っている。
fact validBeforeChange { all a: Area | a not in a.^outer and a.outer.event in a.event }

// 一件の変更。to が空なら、外側を無しにする。
one sig Change { target: one Area, to: lone Area }
// 変更した後の、外側のエリア。
fun changed: Area -> Area { (outer - (Change.target <: outer)) + (Change.target -> Change.to) }

// 変更を認める条件：同じイベントのエリアで、新しい外側からたどっても、自分に戻らない。
pred sameEvent { Change.to.event in Change.target.event }
pred noReturn { Change.target not in Change.to.*outer }
pred accepted { sameEvent and noReturn }

assert acceptedChangeMakesNoLoop { accepted implies no a: Area | a in a.^changed }
assert outerInSameEvent { accepted implies all a: Area | a.changed.event in a.event }
assert rejectedOnlyWhenBroken {
  not accepted implies (some a: Area | a in a.^changed) or (some a: Area | a.changed.event not in a.event)
}
check acceptedChangeMakesNoLoop for 5 but 2 Event expect 0
check outerInSameEvent for 5 but 2 Event expect 0
check rejectedOnlyWhenBroken for 5 but 2 Event expect 0

// 前件に届く例
run firstOuterAccepted { accepted and no outer and some Change.to } for 5 but 2 Event expect 1
run threeLevelsAccepted { accepted and some Change.to and some a: Area | #a.^changed = 2 } for 5 but 2 Event expect 1
// 同じイベントの三つのエリアが輪になる変更は、拒まれる。
run loopOfThreeRejected { sameEvent and not accepted and #(Change.target.^changed) = 3 } for 5 but 2 Event expect 1
// 輪にならなくても、別のイベントのエリアを外側にする変更は、拒まれる。
run otherEventRejected { noReturn and not accepted } for 5 but 2 Event expect 1
