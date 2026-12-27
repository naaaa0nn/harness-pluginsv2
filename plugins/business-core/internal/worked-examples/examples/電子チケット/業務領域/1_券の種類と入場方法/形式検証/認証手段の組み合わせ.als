// 決めてよい入場方法なら、オフライン入場のエリアに、来場者の端末を使えない人が入れ、人が倒れる危険のあるエリアで、同じ1回が二つの入口で使われないか。
// 決まりと性質：
//   入場方法の業務知識「状態不変条件3」 → usableWithoutDevice、rejectedOnlyWhenNeeded
//   入場方法の業務知識「状態不変条件5」 → noMoreThanSold、rejectedOnlyWhenNeeded
//
// 状態不変条件3は、認証手段の名前で条件を定め、その理由を、来場者の端末が要るかで述べている。
// 名前で書いた条件が、理由に書いた結果と過不足なく合うかを、オフライン入場と認証手段のすべての組み合わせで確かめる。
// 変更の重なりは「認証手段の重なり.qnt」で調べる。

abstract sig Method {}
one sig Screen, Paper, Face extends Method {}
// 来場者の端末の要る認証手段。
fun needsDevice: set Method { Screen }

// 認証手段が一つも無い入場方法は、「変更」が拒むので、初めから除く。
sig Area { methods: some Method }
sig OfflineAdmission in Area {}      // オフライン入場を認めるエリア
sig Crowded in Area {}               // 混雑で人が倒れる危険のあるエリア
sig ManyGates in Area {}             // 入口が二つ以上あるエリア

// 入場方法の業務知識「変更」：オフライン入場を認めるなら、紙の QR か顔を入れる。倒れる危険があれば、オフライン入場を認めるのは入口が一つのときだけである。
pred accepted[a: Area] {
  a in OfflineAdmission implies some a.methods & (Paper + Face)
  a in Crowded & OfflineAdmission implies a not in ManyGates
}

pred usable[a: Area] { a in OfflineAdmission implies some a.methods - needsDevice }
// 同じ1回が二つの入口で使われるのは、オフラインの入口が二つ以上ある時である。
pred onlySold[a: Area] { not (a in Crowded and a in OfflineAdmission and a in ManyGates) }

assert usableWithoutDevice { all a: Area | accepted[a] implies usable[a] }
assert noMoreThanSold { all a: Area | accepted[a] implies onlySold[a] }
assert rejectedOnlyWhenNeeded { all a: Area | not accepted[a] implies not (usable[a] and onlySold[a]) }
check usableWithoutDevice for 4 expect 0
check noMoreThanSold for 4 expect 0
check rejectedOnlyWhenNeeded for 4 expect 0

// 前件に届く例
run screenWithFace { some a: OfflineAdmission | accepted[a] and a.methods = Screen + Face } for 4 expect 1
run screenOnlyOnline { some a: Area - OfflineAdmission | accepted[a] and a.methods = Screen } for 4 expect 1
run frontArea { some a: Crowded & OfflineAdmission - ManyGates | accepted[a] and a.methods = Screen + Paper } for 4 expect 1
run twoGatesRejected { some a: Crowded & OfflineAdmission & ManyGates | not accepted[a] and usable[a] } for 4 expect 1
run screenOnlyRejected { some a: OfflineAdmission | not accepted[a] and a.methods = Screen } for 4 expect 1
