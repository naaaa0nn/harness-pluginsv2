// 離れた二つの入口に入った時刻の差から、別の二人が入ったことに気づけ、同じ人を疑わないか（直した後）。
// 確かめる決まりと、性質の名前：
//   入場の精算の業務知識「移動できない時間差の疑い」（目的3「超えた入場と、別の人や払わない人が入った疑いを、調べて直せるうちに知る」）
//     「同じ人が入ったなら、疑わない」             neverDoubtSame
//     「同時に入った二人は、必ず疑う」             findsTogether
//     「15分以上空ければ、二人でも見逃す」         missesAfterFifteen
//     何分まで必ず気づけるか                       findsWithinEleven
//
// 捨てたもの：回数、顔、二つのほかの入口。一つの権利で、川下口と川上口に一度ずつ入ったとする。
// 時刻は0分から30分、時計のずれは前後12分まで、測る誤差は端末ごとに前後1分までの、1分きざみのすべての組み合わせを調べる。
// 測れなかった端末と、前と後で1分より違う端末は、疑いに使わないので扱わない。
//
// **見逃すことと、誤って疑うことを、別々に調べる。** 疑わなければ誤らず、すべて疑えば見逃さないからである。
//
//   alloy exec -f -t none 離れた入口の時間差.als
//     → すべて期待どおり。四つの性質に反例は無い。同じ人が15分で移った例、12分空けた二人を見逃す例、時計のずれで近く見えただけの例がある。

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

// 直した時刻の差が、15分から二台ぶんの誤差の2分を引いた、13分より短ければ疑う。
pred doubt { apart[corrected[Down], corrected[Up]] < 13 }

assert neverDoubtSame { some SamePerson implies not doubt }
check neverDoubtSame for 1 but 7 Int expect 0

assert findsTogether { (no SamePerson and Down.at = Up.at) implies doubt }
check findsTogether for 1 but 7 Int expect 0

assert findsWithinEleven { (no SamePerson and apart[Down.at, Up.at] < 11) implies doubt }
check findsWithinEleven for 1 but 7 Int expect 0

assert missesAfterFifteen { apart[Down.at, Up.at] >= 15 implies not doubt }
check missesAfterFifteen for 1 but 7 Int expect 0

// 前件に届く例：同じ人が、最も短い15分で移った。
run sameInFifteen { some SamePerson and apart[Down.at, Up.at] = 15 } for 1 but 7 Int expect 1
// 別の二人が、12分空けて入ると、見逃すことがある。
run missedTwo { no SamePerson and apart[Down.at, Up.at] = 12 and not doubt } for 1 but 7 Int expect 1
// 端末の時刻では13分より近いが、ずれを直すと疑わない（BDD-ADMISSION-SETTLEMENT-014）。
run onlyLooksClose { some SamePerson and apart[recorded[Down], recorded[Up]] < 13 and not doubt } for 1 but 7 Int expect 1
