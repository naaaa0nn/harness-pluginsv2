// 認証手段の組み合わせ.als の決まりを、一つずつ変える。結果は、検証の記録.md にある。

abstract sig Method {}
one sig Screen, Paper, Face extends Method {}
fun needsDevice: set Method { Screen }

sig Area { methods: some Method }
sig OfflineAdmission in Area {}
sig Crowded in Area {}
sig ManyGates in Area {}

// 紙の QR か顔があることを確かめない。
pred acceptedAnyMethod[a: Area] { a in Crowded & OfflineAdmission implies a not in ManyGates }
// 倒れる危険のあるエリアで、入口の数を確かめない。
pred acceptedManyGates[a: Area] { a in OfflineAdmission implies some a.methods & (Paper + Face) }

pred usable[a: Area] { a in OfflineAdmission implies some a.methods - needsDevice }
pred onlySold[a: Area] { not (a in Crowded and a in OfflineAdmission and a in ManyGates) }

assert usableIfAnyMethod { all a: Area | acceptedAnyMethod[a] implies usable[a] }
assert soldOnlyIfGatesUnchecked { all a: Area | acceptedManyGates[a] implies onlySold[a] }
check usableIfAnyMethod for 4 expect 1
check soldOnlyIfGatesUnchecked for 4 expect 1
