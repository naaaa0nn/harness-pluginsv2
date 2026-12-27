// 決めてよい入場方法なら、オフライン入場のエリアに、電波も来場者の端末も使えない人が入れ、人が倒れる危険のあるエリアに、売った数より多くの人が入らないか（直した後）。
// 確かめる決まりと性質：
//   入場方法の業務知識「状態不変条件3」、BDD-EVENT-SETTINGS-007、008 → usableWithoutSignalOrDevice、rejectedOnlyWhenNeeded
//   入場方法の業務知識「状態不変条件5」、BDD-EVENT-SETTINGS-021、022 → noMoreThanSold、rejectedOnlyWhenNeeded
//
// 状態不変条件3は、認証手段の名前で条件を定め、その理由を、電波が要るかと、来場者の端末が要るかで述べている。
// 名前で書いた条件が、理由に書いた結果と過不足なく合うかを、オフライン入場と認証手段のすべての組み合わせで確かめる。
// 変更の重なりは「認証手段の重なり.qnt」で調べる。
//
//   alloy exec -f -t none 認証手段の組み合わせ.als
//     → すべて期待どおり。反例は無い。オフライン入場で画面の QR と顔、オンライン入場でスタンプだけを認める例と、画面の QR だけを拒む例がある。

abstract sig Method {}
one sig Screen, Paper, Face, Stamp extends Method {}
// 状態不変条件3の理由にある、電波の要る認証手段と、来場者の端末の要る認証手段。
fun needsSignal: set Method { Stamp }
fun needsDevice: set Method { Screen + Stamp }

// 認証手段が一つも無い入場方法は、「変更」が拒むので、初めから除く。
sig Area { methods: some Method }
sig OfflineAdmission in Area {}      // オフライン入場を認めるエリア
sig Crowded in Area {}               // 混雑で人が倒れる危険のあるエリア
sig ManyGates in Area {}             // 入口が二つ以上あるエリア
// 来場者の端末が、入れるかを判定する認証手段。
fun judgedByVisitor: set Method { Stamp }

// 入場方法の業務知識「変更」：オフライン入場を認めるなら、スタンプを入れず、紙の QR か顔を入れる。
// 倒れる危険があれば、スタンプを入れず、オフライン入場を認めるのは入口が一つのときだけである。
pred accepted[a: Area] {
  a in OfflineAdmission implies Stamp not in a.methods and some a.methods & (Paper + Face)
  a in Crowded implies Stamp not in a.methods and (a in OfflineAdmission implies a not in ManyGates)
}

// オフライン入場のエリアでは、電波の要る認証手段を受けず、来場者の端末の要らない認証手段がある。
pred usable[a: Area] { a in OfflineAdmission implies no a.methods & needsSignal and some a.methods - needsDevice }

// 倒れる危険のあるエリアでは、払わない人も、同じ1回で別の入口から入る人も、加わらない。
pred onlySold[a: Area] { a in Crowded implies no a.methods & judgedByVisitor and not (a in OfflineAdmission and a in ManyGates) }

assert usableWithoutSignalOrDevice { all a: Area | accepted[a] implies usable[a] }
assert noMoreThanSold { all a: Area | accepted[a] implies onlySold[a] }
assert rejectedOnlyWhenNeeded { all a: Area | not accepted[a] implies not (usable[a] and onlySold[a]) }
check usableWithoutSignalOrDevice for 4 expect 0
check noMoreThanSold for 4 expect 0
check rejectedOnlyWhenNeeded for 4 expect 0

// 前件に届く例
run screenWithFace { some a: OfflineAdmission | accepted[a] and a.methods = Screen + Face } for 4 expect 1
run stampOnline { some a: Area - OfflineAdmission | accepted[a] and a.methods = Stamp } for 4 expect 1
run frontArea { some a: Crowded & OfflineAdmission - ManyGates | accepted[a] and a.methods = Screen + Paper } for 4 expect 1
run twoGatesRejected { some a: Crowded & OfflineAdmission & ManyGates | not accepted[a] and usable[a] } for 4 expect 1
run crowdedStampRejected { some a: Crowded - OfflineAdmission | not accepted[a] and a.methods = Stamp } for 4 expect 1
run screenOnlyRejected { some a: OfflineAdmission | not accepted[a] and a.methods = Screen } for 4 expect 1
