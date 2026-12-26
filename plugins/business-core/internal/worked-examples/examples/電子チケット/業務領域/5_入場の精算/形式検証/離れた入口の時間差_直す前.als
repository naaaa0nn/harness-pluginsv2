// 離れた二つの入口に入った時刻の差から、別の二人が入ったことに気づけ、同じ人を疑わないか（直す前）。
// 前提、範囲、捨てたものは「離れた入口の時間差.als」と同じである。比べ方だけが違う三つの案を並べる。
//
//   alloy exec -f -t none 離れた入口の時間差_直す前.als
//     → すべて期待どおり。案1と案2は同じ人を疑う反例、案3は同時に入った二人を見逃す反例がある。

abstract sig Gate {
  at: one Int,       // 本当に入った時刻（分）
  drift: one Int,    // 端末の時計のずれ
  error: one Int     // ずれを測った時の誤差
}
one sig Down, Up extends Gate {}   // 川下口と川上口
lone sig SamePerson {}             // あれば、同じ人が二つの入口に入った

fun apart[x, y: Int]: Int { x >= y implies minus[x, y] else minus[y, x] }

// 前提：榊が測った最も短い時間は15分なので、同じ人の二つの入場は15分以上離れている。
fact {
  all g: Gate | g.at >= 0 and g.at <= 30 and g.drift >= -12 and g.drift <= 12 and g.error >= -1 and g.error <= 1
  some SamePerson implies apart[Down.at, Up.at] >= 15
}

fun recorded[g: Gate]: Int { plus[g.at, g.drift] }                       // 端末が記した時刻
fun corrected[g: Gate]: Int { minus[recorded[g], plus[g.drift, g.error]] } // 測ったずれで直した時刻

// 案1：時計のずれを直さない。時計のずれだけで、同じ人を疑う。
pred doubtByRawClock { apart[recorded[Down], recorded[Up]] < 13 }
assert rawClockNeverDoubtsSame { some SamePerson implies not doubtByRawClock }
check rawClockNeverDoubtsSame for 1 but 7 Int expect 1

// 案2：ずれは直すが、測る誤差を見込まない。15分で移った人を疑う。
pred doubtWithoutMargin { apart[corrected[Down], corrected[Up]] < 15 }
assert noMarginNeverDoubtsSame { some SamePerson implies not doubtWithoutMargin }
check noMarginNeverDoubtsSame for 1 but 7 Int expect 1

// 案3：直した時刻が同じときだけ疑う。同時に入った二人を、誤差のために見逃す。
pred doubtOnlyWhenEqual { apart[corrected[Down], corrected[Up]] < 1 }
assert equalOnlyFindsTogether { (no SamePerson and Down.at = Up.at) implies doubtOnlyWhenEqual }
check equalOnlyFindsTogether for 1 but 7 Int expect 1
// 案3は、同じ人を疑わない。誤って疑わないことだけを見ていると、見逃しに気づけない。
assert equalOnlyNeverDoubtsSame { some SamePerson implies not doubtOnlyWhenEqual }
check equalOnlyNeverDoubtsSame for 1 but 7 Int expect 0
