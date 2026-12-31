// 貸した事実、返した事実、貸出中の行が、食い違わないかを調べる。
// 検証する資料：問題設定「決まり」、0001_lending.sql の制約、item.sql の文。
// 省いたこと：10冊の上限と、操作が重なる順序（同時の貸出と返却.qnt で調べる）、日時、未登録の利用者。
// loan の行は、ID ごとに Loan の一つで表す。loan_return は返した貸出の集合で表すので、同じ貸出の返した事実が二行になる形は表さない。
module lending_records

sig Item {}
sig Member {}
sig Loan { item: one Item, by: one Member }                 // 貸した事実の一行
sig Active { ofItem: one Item, ofLoan: one Loan, ofMember: one Member } // 貸出中の一行。三つの列が同じ行も、二行ありうる

// ある時点の三つの表。
sig Db { loans: set Loan, returned: set Loan, active: set Active }

// 外す条件。一つも外さないのが、今の制約と SQL である。
abstract sig Guard {}
one sig OnePerItem, MatchesLoan, ReturnedOnce,          // 表の制約
  WriteActive, DeleteActive, WriteReturn, DeleteSeenLoan extends Guard {} // SQL がすること
one sig Removed { off: set Guard }
pred applies[g: Guard] { g not in Removed.off }
pred only[g: set Guard] { Removed.off = g }

// ---- 表の制約 ----
pred constraints[d: Db] {
  d.returned in d.loans                                                                    // loan_return の外部キー
  applies[OnePerItem] implies all disj x, y: d.active | x.ofItem != y.ofItem                // active_loan の主キー
  applies[MatchesLoan] implies all x: d.active | x.ofLoan in d.loans and matches[x]         // 三つの列の外部キー
}
pred matches[x: Active] { x.ofItem = x.ofLoan.item and x.ofMember = x.ofLoan.by }

// ---- 決まりから書いた性質 ----
// 決まり2：貸せるのは、空きの蔵書だけである。一冊に、返していない貸出は一件までになる。
pred oneOpenLoan[d: Db] { all disj x, y: d.loans - d.returned | x.item != y.item }
// 決まり7：貸した事実と返した事実が残る。返していない貸出と、貸出中の行が一致する。
pred recordsAgree[d: Db] { d.active.ofLoan = d.loans - d.returned }
// 貸出中の行は、貸した事実と同じ蔵書と利用者を指し、一冊に一件、一つの貸出に一件である。
pred rowsMatch[d: Db] { all x: d.active | matches[x] }
pred oneRowPerItem[d: Db] { all disj x, y: d.active | x.ofItem != y.ofItem }
pred oneRowPerLoan[d: Db] { all disj x, y: d.active | x.ofLoan != y.ofLoan }
pred sound[d: Db] { oneOpenLoan[d] and recordsAgree[d] and rowsMatch[d] and oneRowPerItem[d] and oneRowPerLoan[d] }

// ---- 操作。読んだ値が古くてもよいので、どの貸出、どの蔵書についても試す ----
pred lend[b, a: Db, l: Loan] {
  l not in b.loans
  a.loans = b.loans + l and a.returned = b.returned
  applies[WriteActive] implies (some x: Active - b.active | x.ofLoan = l and matches[x] and a.active = b.active + x)
    else a.active = b.active
  constraints[a]                                             // 制約に反すれば、何も残らない
}
// l は、少し前に読んだ貸出である。今も続いているとは限らない。
pred return[b, a: Db, l: Loan] {
  l in b.loans
  let gone = { x: b.active | x.ofItem = l.item and (applies[DeleteSeenLoan] implies x.ofLoan = l) } {
    applies[DeleteActive] implies (some gone and a.active = b.active - gone) else a.active = b.active // 0件なら断る
  }
  applies[WriteReturn] implies {
    applies[ReturnedOnce] implies l not in b.returned        // loan_return の主キー
    a.returned = b.returned + l
  } else a.returned = b.returned
  a.loans = b.loans
  constraints[a]
}
// 食い違いの無い状態から一回操作しても、食い違わない。
pred keeps { all b, a: Db, l: Loan | (sound[b] and constraints[b] and (lend[b, a, l] or return[b, a, l])) implies sound[a] }

// ---- 一：表の制約だけで、どこまで止まるか ----
pred rowsHold { all d: Db | constraints[d] implies (rowsMatch[d] and oneRowPerItem[d] and oneRowPerLoan[d]) }
// 一つの貸出に一件であること（oneRowPerLoan）も、この二つから導かれるので、loan_id に一意制約を置かない。
check rowsAsDesigned    { only[none] implies rowsHold } for 5 but 1 Db expect 0
check offOnePerItem     { only[OnePerItem] implies rowsHold } for 5 but 1 Db expect 1
check offMatchesLoan    { only[MatchesLoan] implies rowsHold } for 5 but 1 Db expect 1
// 制約は、次の二つの食い違いを止めない。
run returnedStillActive { only[none] and some d: Db | constraints[d] and some d.active.ofLoan & d.returned } for 5 but 1 Db expect 1
run openWithoutActive   { only[none] and some d: Db | constraints[d] and some d.loans - d.returned - d.active.ofLoan } for 5 but 1 Db expect 1

// ---- 二：今の SQL は、食い違わせないか ----
check writesAsDesigned  { only[none] implies keeps } for 5 but 2 Db expect 0
check offWriteActive    { only[WriteActive] implies keeps } for 5 but 2 Db expect 1
check offDeleteActive   { only[DeleteActive] implies keeps } for 5 but 2 Db expect 1
check offWriteReturn    { only[WriteReturn] implies keeps } for 5 but 2 Db expect 1
check lendOffOnePerItem { only[OnePerItem] implies keeps } for 5 but 2 Db expect 1
// 読んだ貸出を条件にしなくても、二度目の返却は loan_return の主キーが止める。両方を外すと、次の人の貸出が消える。
check offDeleteSeenLoan { only[DeleteSeenLoan] implies keeps } for 5 but 2 Db expect 0
check offReturnedOnce   { only[ReturnedOnce] implies keeps } for 5 but 2 Db expect 0
check offBoth           { only[DeleteSeenLoan + ReturnedOnce] implies keeps } for 5 but 2 Db expect 1

// ---- 場面があることを確かめる。無ければ、上の「違反が無い」は何も調べていない ----
run lendAgain {
  only[none] and some b, a: Db, l: Loan, old: b.returned | sound[b] and constraints[b] and old.item = l.item and lend[b, a, l]
} for 5 but 2 Db expect 1
run returnOne { only[none] and some b, a: Db, l: Loan | sound[b] and constraints[b] and #b.active > 1 and return[b, a, l] } for 5 but 2 Db expect 1
// 読んだ貸出はもう返され、次の人が同じ蔵書を借りている。
run staleReturn {
  only[none] and some b: Db, l: b.returned, x: b.active | sound[b] and constraints[b] and x.ofItem = l.item and x.ofMember != l.by
} for 5 but 1 Db expect 1
