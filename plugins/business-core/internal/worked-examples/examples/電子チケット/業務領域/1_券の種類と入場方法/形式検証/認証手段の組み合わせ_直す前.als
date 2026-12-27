// 決めてよい入場方法なら、オフライン入場のエリアに、電波も来場者の端末も使えない人が入れ、人が倒れる危険のあるエリアに、売った数より多くの人が入らないか（直す前）。
// 確かめる決まり、性質、捨てたものは「認証手段の組み合わせ.als」と同じである。認める条件から、一つずつ外した形を並べる。
//
//   alloy exec -f -t none 認証手段の組み合わせ_直す前.als
//     → 四つとも反例が出る。案1では画面の QR だけになり、電池の切れた人が入れない。案2では、電波の要るスタンプを受ける。
//       案3では、倒れる危険のあるエリアでスタンプを受ける。案4では、そのエリアの二つの入口が、同じ1回で二人を入れうる。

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
fun judgedByVisitor: set Method { Stamp }

// 案1：紙の QR か顔があることを確かめない。
pred acceptedOnlyNoStamp[a: Area] { a in OfflineAdmission implies Stamp not in a.methods }
// 案2：スタンプが無いことを確かめない。
pred acceptedOnlyPaperOrFace[a: Area] { a in OfflineAdmission implies some a.methods & (Paper + Face) }

// オフライン入場のエリアでは、電波の要る認証手段を受けず、来場者の端末の要らない認証手段がある。
pred usable[a: Area] { a in OfflineAdmission implies no a.methods & needsSignal and some a.methods - needsDevice }

// 案3：倒れる危険のあるエリアで、スタンプが無いことを確かめない。
pred acceptedStampInCrowd[a: Area] { a in OfflineAdmission implies Stamp not in a.methods and some a.methods & (Paper + Face) and (a in Crowded implies a not in ManyGates) }
// 案4：倒れる危険のあるエリアで、入口の数を確かめない。
pred acceptedManyGates[a: Area] {
  a in OfflineAdmission implies Stamp not in a.methods and some a.methods & (Paper + Face)
  a in Crowded implies Stamp not in a.methods
}
pred onlySold[a: Area] { a in Crowded implies no a.methods & judgedByVisitor and not (a in OfflineAdmission and a in ManyGates) }

assert usableIfNoStamp { all a: Area | acceptedOnlyNoStamp[a] implies usable[a] }
assert usableIfPaperOrFace { all a: Area | acceptedOnlyPaperOrFace[a] implies usable[a] }
assert soldOnlyIfStampUnchecked { all a: Area | acceptedStampInCrowd[a] implies onlySold[a] }
assert soldOnlyIfGatesUnchecked { all a: Area | acceptedManyGates[a] implies onlySold[a] }
check soldOnlyIfStampUnchecked for 4 expect 1
check soldOnlyIfGatesUnchecked for 4 expect 1
check usableIfNoStamp for 4 expect 1
check usableIfPaperOrFace for 4 expect 1
