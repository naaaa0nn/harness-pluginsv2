// 貸出の状態、起きたことの記録、貸出停止とその原因が、食い違わないかを調べる。
// 検証する資料：問題設定「決まり」、0001_lending.sql の制約、item.sql の文、ItemRepository の ApplyLent と ApplyReturned。
// 省いたこと：10冊の上限、延滞と貸出停止で断ること、断る理由、時刻の順（同時の貸出と返却.qnt で調べる）、貸出停止の長さ。
module lending_records

sig Item {}
sig Member {}
sig Loan { item: one Item, by: one Member }                // loan の一行。状態は Db.onLoan が持つ
sig Lent { of: one Loan }                                  // item_lent の一行
sig Back { of: one Loan }                                  // item_returned の一行。主キーを外しても区別できるように、行を分ける
sig LateBack in Back {}                                    // そのうち、期限の日を過ぎて返したもの
sig Suspension { who: one Member }                         // member_suspended の一行
sig Cause { late: one Loan, to: one Suspension }           // late_return_suspension の一行

// ある時点の表。onLoan は、status が on_loan の貸出である。
sig Db { loans, onLoan: set Loan, lents: set Lent, backs: set Back, suspensions: set Suspension, causes: set Cause }

// 外す条件。一つも外さないのが、今の制約とコードである。
abstract sig Guard {}
one sig OneOnLoan, ReturnedOnce,                           // 表の制約
  ReadFree, OnlyOnLoan, WriteStatus, WriteLent, WriteReturned, WriteSuspension, SuspendBorrower, WriteCause extends Guard {} // コードがすること
one sig Removed { off: set Guard }
pred applies[g: Guard] { g not in Removed.off }
pred only[g: set Guard] { Removed.off = g }

// 表の制約。外部キーと、外せるようにした二つの一意性。
pred constraints[d: Db] {
  d.onLoan in d.loans and d.lents.of in d.loans and d.backs.of in d.loans
  d.causes.late in d.backs.of and d.causes.to in d.suspensions
  all disj x, y: d.lents | x.of != y.of
  all disj x, y: d.causes | x.late != y.late
  applies[OneOnLoan] implies all disj x, y: d.onLoan | x.item != y.item
  applies[ReturnedOnce] implies all disj x, y: d.backs | x.of != y.of
}

// ---- 決まりから書いた性質 ----
// 決まり2：一冊に、貸出中の貸出は一件までである。
pred oneOpenLoan[d: Db] { all disj x, y: d.onLoan | x.item != y.item }
// 決まり3：一つの貸出が返るのは、一度だけである。
pred oneReturn[d: Db] { all disj x, y: d.backs | x.of != y.of }
// 決まり7：どの貸出にも、貸したことが残る。
pred lentKept[d: Db] { d.loans = d.lents.of }
// 決まり7：返却済みの貸出と、返されたことの残る貸出が、一致する。
pred statusAgrees[d: Db] { d.onLoan = d.loans - d.backs.of }
// 決まり9、10：遅れた返却一回に、借りた人の貸出停止が一件ある。ほかの理由の貸出停止は無い。
pred suspensionAgrees[d: Db] {
  d.causes.late = (d.backs & LateBack).of and d.causes.to = d.suspensions
  all disj x, y: d.causes | x.to != y.to
  all c: d.causes | c.to.who = c.late.by
}
pred sound[d: Db] { oneOpenLoan[d] and oneReturn[d] and lentKept[d] and statusAgrees[d] and suspensionAgrees[d] }

// ---- 操作。seen は、少し前に読んだ表である。今の表は、その後に進んでいることがある ----
pred earlier[seen, b: Db] {
  seen.loans in b.loans and seen.lents in b.lents and seen.backs in b.backs and seen.suspensions in b.suspensions and seen.causes in b.causes
  sound[seen] and constraints[seen]
}
pred lend[seen, b, a: Db, l: Loan] {
  earlier[seen, b] and l not in b.loans
  applies[ReadFree] implies l.item not in seen.onLoan.item
  a.loans = b.loans + l and a.onLoan = b.onLoan + l
  applies[WriteLent] implies { some r: Lent - b.lents | r.of = l and a.lents = b.lents + r } else a.lents = b.lents
  a.backs = b.backs and a.suspensions = b.suspensions and a.causes = b.causes
  constraints[a]                                           // 制約に反すれば、何も残らない
}
pred return[seen, b, a: Db, r: Back] {
  earlier[seen, b] and r not in b.backs and r.of in seen.onLoan
  applies[OnlyOnLoan] implies r.of in b.onLoan             // 更新が0件なら断る
  a.loans = b.loans and a.lents = b.lents
  a.onLoan = b.onLoan - { l: r.of | applies[WriteStatus] }
  a.backs = b.backs + { x: r | applies[WriteReturned] }
  (r in LateBack and applies[WriteSuspension]) implies {
    some s: Suspension - b.suspensions {
      applies[SuspendBorrower] implies s.who = r.of.by
      a.suspensions = b.suspensions + s
      applies[WriteCause] implies { some c: Cause - b.causes | c.late = r.of and c.to = s and a.causes = b.causes + c } else a.causes = b.causes
    }
  } else { a.suspensions = b.suspensions and a.causes = b.causes }
  constraints[a]
}
// 食い違いの無い状態から一回操作しても、食い違わない。
pred oneStep[seen, b, a: Db] { sound[b] and constraints[b] and ((some l: Loan | lend[seen, b, a, l]) or (some r: Back | return[seen, b, a, r])) }
pred keeps { all seen, b, a: Db | oneStep[seen, b, a] implies sound[a] }

// ---- 一：表の制約だけで、止まる食い違いと、止まらない食い違い ----
run openTwice            { only[none] and some d: Db | constraints[d] and not oneOpenLoan[d] } for 5 but 1 Db expect 0
run returnedTwice        { only[none] and some d: Db | constraints[d] and not oneReturn[d] } for 5 but 1 Db expect 0
run causeWithoutReturn   { only[none] and some d: Db, c: d.causes | constraints[d] and c.late not in d.backs.of } for 5 but 1 Db expect 0
run returnedWithoutRecord { only[none] and some d: Db, l: d.loans - d.onLoan | constraints[d] and l not in d.backs.of } for 5 but 1 Db expect 1
run onLoanWithRecord     { only[none] and some d: Db, l: d.onLoan | constraints[d] and l in d.backs.of } for 5 but 1 Db expect 1
run lentMissing          { only[none] and some d: Db, l: d.loans | constraints[d] and l not in d.lents.of } for 5 but 1 Db expect 1
run suspensionMissing    { only[none] and some d: Db, b: d.backs & LateBack | constraints[d] and b.of not in d.causes.late } for 5 but 1 Db expect 1
run otherSuspended       { only[none] and some d: Db, c: d.causes | constraints[d] and c.to.who != c.late.by } for 5 but 1 Db expect 1
run causeMissing         { only[none] and some d: Db, s: d.suspensions | constraints[d] and s not in d.causes.to } for 5 but 1 Db expect 1
run onTimeSuspended      { only[none] and some d: Db, b: d.backs - LateBack | constraints[d] and oneReturn[d] and b.of in d.causes.late } for 5 but 1 Db expect 1

// ---- 二：今の制約とコードは、食い違わせないか ----
check writesAsDesigned   { only[none] implies keeps } for 5 but 3 Db expect 0
check offOneOnLoan       { only[OneOnLoan] implies keeps } for 5 but 3 Db expect 1
check offReadFree        { only[ReadFree] implies keeps } for 5 but 3 Db expect 0
// 二度目の返却は、更新の条件と主キーが重ねて止める。両方外すと残る。
check offReturnedOnce    { only[ReturnedOnce] implies keeps } for 5 but 3 Db expect 0
check offOnlyOnLoan      { only[OnlyOnLoan] implies keeps } for 5 but 3 Db expect 0
check offBothReturnGuards { only[ReturnedOnce + OnlyOnLoan] implies keeps } for 5 but 3 Db expect 1
check offWriteStatus     { only[WriteStatus] implies keeps } for 5 but 3 Db expect 1
check offWriteLent       { only[WriteLent] implies keeps } for 5 but 3 Db expect 1
check offWriteReturned   { only[WriteReturned] implies keeps } for 5 but 3 Db expect 1
check offWriteSuspension { only[WriteSuspension] implies keeps } for 5 but 3 Db expect 1
check offSuspendBorrower { only[SuspendBorrower] implies keeps } for 5 but 3 Db expect 1
check offWriteCause      { only[WriteCause] implies keeps } for 5 but 3 Db expect 1

// ---- 場面があることを確かめる。無ければ、上の「違反が無い」は何も調べていない ----
run lendAgain {
  only[none] and some seen, b, a: Db, l: Loan | sound[b] and constraints[b] and l.item in (b.loans - b.onLoan).item and lend[seen, b, a, l]
} for 5 but 3 Db expect 1
run returnLate {
  only[none] and some seen, b, a: Db, r: Back | sound[b] and constraints[b] and #b.onLoan > 1 and return[seen, b, a, r] and a.suspensions != b.suspensions
} for 5 but 3 Db expect 1
// 読んだ時は貸出中だったが、もう返され、次の人が同じ蔵書を借りている。
run staleLoan {
  only[none] and some seen, b: Db, l: seen.onLoan, x: b.onLoan | earlier[seen, b] and sound[b] and constraints[b] and x.item = l.item and x.by != l.by
} for 5 but 2 Db expect 1
