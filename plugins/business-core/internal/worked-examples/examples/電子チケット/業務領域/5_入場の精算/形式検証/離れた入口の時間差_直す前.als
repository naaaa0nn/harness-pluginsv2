// 離れた入口の時間差.als の比べ方と前提を、一つずつ変える。
// 時刻、ずれ、誤差の範囲は、離れた入口の時間差.als と同じである。どの assert に反例があるかは、検証の記録.md にある。

abstract sig Gate {
  at: one Int,       // 本当に入った時刻（分）
  drift: one Int,    // 端末の時計のずれ
  error: one Int     // ずれを測った時の誤差
}
one sig Down, Up extends Gate {}   // 川下口と川上口
lone sig SamePerson {}             // あれば、同じ人が二つの入口に入った

fun apart[x, y: Int]: Int { x >= y implies minus[x, y] else minus[y, x] }

fact { all g: Gate | g.at >= 0 and g.at <= 30 and g.drift >= -12 and g.drift <= 12 and g.error >= -1 and g.error <= 1 }
// 前提：同じ人の二つの入場は、15分以上離れている。
pred sameWalks { some SamePerson and apart[Down.at, Up.at] >= 15 }

fun recorded[g: Gate]: Int { plus[g.at, g.drift] }                       // 端末が記した時刻
fun corrected[g: Gate]: Int { minus[recorded[g], plus[g.drift, g.error]] } // 測ったずれで直した時刻

// 直した時刻の差が、n 分より短ければ疑う。
pred doubtUnder[n: Int] { apart[corrected[Down], corrected[Up]] < n }

// 決まりを変えない。13分で比べる。
assert asAgreedNeverDoubtsSame { sameWalks implies not doubtUnder[13] }
check asAgreedNeverDoubtsSame for 1 but 7 Int expect 0

// 時計のずれを直さない。
assert rawClockNeverDoubtsSame { sameWalks implies not (apart[recorded[Down], recorded[Up]] < 13) }
check rawClockNeverDoubtsSame for 1 but 7 Int expect 1

// 測る誤差を見込まない。15分で比べる。
assert noMarginNeverDoubtsSame { sameWalks implies not doubtUnder[15] }
check noMarginNeverDoubtsSame for 1 but 7 Int expect 1

// 誤差を1分しか見込まない。14分で比べる。
assert under14NeverDoubtsSame { sameWalks implies not doubtUnder[14] }
check under14NeverDoubtsSame for 1 but 7 Int expect 1

// 誤差を3分見込む。12分で比べる。
assert under12FindsWithinEleven { (no SamePerson and apart[Down.at, Up.at] < 11) implies doubtUnder[12] }
check under12FindsWithinEleven for 1 but 7 Int expect 1

// 直した時刻が同じときだけ疑う。
assert equalOnlyFindsTogether { (no SamePerson and Down.at = Up.at) implies doubtUnder[1] }
check equalOnlyFindsTogether for 1 but 7 Int expect 1

// 同じ人が、15分より早く移れる。
assert fastWalkerNeverDoubted { some SamePerson implies not doubtUnder[13] }
check fastWalkerNeverDoubted for 1 but 7 Int expect 1
