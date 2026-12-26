// 決めてよい入場方法なら、オフライン入場のエリアに、電波も来場者の端末も使えない人が入れるか（直す前）。
// 確かめる決まり、性質、捨てたものは「認証手段の組み合わせ.als」と同じである。認める条件から、一つずつ外した形を並べる。
//
//   alloy exec -f -t none 認証手段の組み合わせ_直す前.als
//     → 二つとも反例が出る。案1では画面の QR だけになり、電池の切れた人が入れない。案2では、電波の要るスタンプを受ける。

abstract sig Method {}
one sig Screen, Paper, Face, Stamp extends Method {}
// 状態不変条件3の理由にある、電波の要る認証手段と、来場者の端末の要る認証手段。
fun needsSignal: set Method { Stamp }
fun needsDevice: set Method { Screen + Stamp }

// 認証手段が一つも無い入場方法は、「変更」が拒むので、初めから除く。
sig Area { methods: some Method }
sig OfflineAdmission in Area {}      // オフライン入場を認めるエリア

// 案1：紙の QR か顔があることを確かめない。
pred acceptedOnlyNoStamp[a: Area] { a in OfflineAdmission implies Stamp not in a.methods }
// 案2：スタンプが無いことを確かめない。
pred acceptedOnlyPaperOrFace[a: Area] { a in OfflineAdmission implies some a.methods & (Paper + Face) }

// オフライン入場のエリアでは、電波の要る認証手段を受けず、来場者の端末の要らない認証手段がある。
pred usable[a: Area] { a in OfflineAdmission implies no a.methods & needsSignal and some a.methods - needsDevice }

assert usableIfNoStamp { all a: Area | acceptedOnlyNoStamp[a] implies usable[a] }
assert usableIfPaperOrFace { all a: Area | acceptedOnlyPaperOrFace[a] implies usable[a] }
check usableIfNoStamp for 4 expect 1
check usableIfPaperOrFace for 4 expect 1
