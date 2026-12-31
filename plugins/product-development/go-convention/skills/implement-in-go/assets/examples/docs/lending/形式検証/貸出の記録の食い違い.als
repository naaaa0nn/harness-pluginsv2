// 貸したこと、返したこと、罰則の三つの記録が、食い違わないかを調べる。
// 検証する資料：問題設定「決まり」、0001_lending.sql の制約、item.sql の文、蔵書の Lend と Return。
// 省いたこと：10冊の上限、延滞と罰則で断ること、断る理由（同時の貸出と返却.qnt で調べる）、未登録の利用者、罰則期間の長さ。
module lending_records
open util/ordering[No] as order
open util/ordering[Time] as time

sig Item {}
sig Member {}
sig No {}                                                  // 貸出の番号
sig Time {}                                                // 時刻と、返却期限の日の終わり
sig Loan { item: one Item, by: one Member, num: one No, lentAt: one Time, due: one Time }  // loan の一行
sig Back { of: one Loan, at: one Time }                    // loan_return の一行。番号の組でなく行を指すので、主キーを外しても貸出を取り違えない

// ある時点の三つの表。penalties は loan_penalty で、罰則の付いた貸出を指す。
sig Db { loans: set Loan, backs: set Back, penalties: set Loan }

// 外す条件。一つも外さないのが、今の制約とコードである。
abstract sig Guard {}
one sig UniqueNumber, ReturnedOnce, PrevReturned,          // 表の制約
  LendOnlyFree, NextNumber, LendInOrder, ReturnInOrder, WritePenalty extends Guard {} // コードがすること
one sig Removed { off: set Guard }
pred applies[g: Guard] { g not in Removed.off }
pred only[g: set Guard] { Removed.off = g }

fun open_[d: Db]: set Loan { d.loans - d.backs.of }        // 返していない貸出
fun ofItem[d: Db, i: Item]: set Loan { d.loans & item.i }

// ---- 表の制約 ----
pred constraints[d: Db] {
  applies[PrevReturned] implies all l: d.loans | l.num = order/first or (some b: d.backs | b.of.item = l.item and b.of.num = order/prev[l.num]) // loan の、一つ前の番号の返却への外部キー
  d.backs.of in d.loans                                                                    // loan_return の外部キー
  d.penalties in d.backs.of                                                                // loan_penalty の外部キー
  applies[UniqueNumber] implies all disj x, y: d.loans | x.item != y.item or x.num != y.num // loan の主キー (item_id, loan_no)
  applies[ReturnedOnce] implies all disj x, y: d.backs | x.of != y.of                       // loan_return の主キー
}

// ---- 決まりから書いた性質 ----
// 決まり2：一冊に、返していない貸出は一件までである。
pred oneOpenLoan[d: Db] { all disj x, y: open_[d] | x.item != y.item }
// 決まり3：一つの貸出を返すのは、一度だけである。
pred oneReturn[d: Db] { all disj x, y: d.backs | x.of != y.of }
// 決まり9：罰則があるのは、期限を過ぎて返した貸出だけで、期限を過ぎて返した貸出には必ずある。
pred penaltyAgrees[d: Db] { d.penalties = { l: d.loans | some b: d.backs | b.of = l and time/gt[b.at, l.due] } }
// 決まり12：時刻は、直前の出来事より前にならない。返した時刻は、貸した時刻と同じにもならない。
pred inOrder[d: Db] {
  all b: d.backs | time/lt[b.of.lentAt, b.at]
  all x, y: d.loans, b: d.backs | (x.item = y.item and order/lt[x.num, y.num] and b.of = x) implies time/lte[b.at, y.lentAt]
  all x, y: d.loans | (x.item = y.item and order/lt[x.num, y.num]) implies time/lte[x.lentAt, y.lentAt]
}
// 番号は、蔵書ごとに1から一つずつ増え、重ならない。
pred numbered[d: Db] {
  all l: d.loans | all n: order/prevs[l.num] | some x: d.loans | x.item = l.item and x.num = n
  all disj x, y: d.loans | x.item != y.item or x.num != y.num
}
// 番号が後の貸出は、前の貸出を返した後のものである。
pred closedBefore[d: Db] { all x, y: d.loans | (x.item = y.item and order/lt[x.num, y.num]) implies x in d.backs.of }
pred sound[d: Db] { oneOpenLoan[d] and oneReturn[d] and penaltyAgrees[d] and inOrder[d] and numbered[d] and closedBefore[d] }

// ---- 操作。seen は、少し前に読んだ履歴である。今の表には、その後の出来事が足されていることがある ----
pred earlier[seen, b: Db] {
  seen.loans in b.loans and seen.backs in b.backs and seen.penalties in b.penalties
  sound[seen] and constraints[seen]
}
pred notBefore[t: Time, d: Db, i: Item] {
  all l: ofItem[d, i] | time/lte[l.lentAt, t]
  all b: d.backs | b.of.item = i implies time/lte[b.at, t]
}
pred lend[seen, b, a: Db, l: Loan] {
  earlier[seen, b] and l not in b.loans and time/lte[l.lentAt, l.due]
  applies[LendOnlyFree] implies no ofItem[seen, l.item] & open_[seen]
  applies[NextNumber] implies { no ofItem[seen, l.item] implies l.num = order/first else l.num = order/next[order/max[ofItem[seen, l.item].num]] }
  applies[LendInOrder] implies notBefore[l.lentAt, seen, l.item]
  a.loans = b.loans + l and a.backs = b.backs and a.penalties = b.penalties
  constraints[a]                                             // 制約に反すれば、何も残らない
}
pred return[seen, b, a: Db, r: Back] {
  earlier[seen, b] and r not in b.backs and r.of in open_[seen]
  applies[ReturnInOrder] implies { notBefore[r.at, seen, r.of.item] and time/gt[r.at, r.of.lentAt] }
  a.loans = b.loans and a.backs = b.backs + r
  a.penalties = b.penalties + { l: r.of | applies[WritePenalty] and time/gt[r.at, l.due] }
  constraints[a]
}
// 食い違いの無い状態から一回操作しても、食い違わない。
pred oneStep[seen, b, a: Db] { sound[b] and constraints[b] and ((some l: Loan | lend[seen, b, a, l]) or (some r: Back | return[seen, b, a, r])) }
pred keeps { all seen, b, a: Db | oneStep[seen, b, a] implies sound[a] }
// 時刻の順のほかは、食い違わない。
pred keepsButTime {
  all seen, b, a: Db | oneStep[seen, b, a] implies (oneOpenLoan[a] and oneReturn[a] and penaltyAgrees[a] and numbered[a] and closedBefore[a])
}

// ---- 一：表の制約だけで、止まる食い違いと、止まらない食い違い ----
run openTwice       { only[none] and some d: Db | constraints[d] and not oneOpenLoan[d] } for 5 but 1 Db expect 0
run numberSkipped   { only[none] and some d: Db | constraints[d] and oneOpenLoan[d] and not numbered[d] } for 5 but 1 Db expect 0
// 一つ前の返却への外部キーが無いと、上の二つは止まらない。
run openTwiceWithoutPrev     { only[PrevReturned] and some d: Db | constraints[d] and not oneOpenLoan[d] } for 5 but 1 Db expect 1
run numberSkippedWithoutPrev { only[PrevReturned] and some d: Db | constraints[d] and oneOpenLoan[d] and not numbered[d] } for 5 but 1 Db expect 1
run timeReversed    { only[none] and some d: Db | constraints[d] and numbered[d] and closedBefore[d] and not inOrder[d] } for 5 but 1 Db expect 1
run penaltyMissing  { only[none] and some d: Db, b: d.backs | constraints[d] and time/gt[b.at, b.of.due] and b.of not in d.penalties } for 5 but 1 Db expect 1
run penaltyUnearned { only[none] and some d: Db, b: d.backs | constraints[d] and time/lte[b.at, b.of.due] and b.of in d.penalties } for 5 but 1 Db expect 1

// ---- 二：今の制約とコードは、食い違わせないか ----
check writesAsDesigned { only[none] implies keeps } for 5 but 3 Db expect 0
check offUniqueNumber  { only[UniqueNumber] implies keeps } for 5 but 3 Db expect 1
check offReturnedOnce  { only[ReturnedOnce] implies keeps } for 5 but 3 Db expect 1
check offPrevReturned  { only[PrevReturned] implies keeps } for 5 but 3 Db expect 0
check offLendOnlyFree  { only[LendOnlyFree] implies keeps } for 5 but 3 Db expect 1
check offNextNumber    { only[NextNumber] implies keeps } for 5 but 3 Db expect 1
// 二重の貸出と番号の抜けは、コードと外部キーが重ねて止める。コードだけを外しても、崩れるのは時刻の順だけで、外部キーも外すと残る。
check offLendOnlyFreeButTime { only[LendOnlyFree] implies keepsButTime } for 5 but 3 Db expect 0
check offNextNumberButTime   { only[NextNumber] implies keepsButTime } for 5 but 3 Db expect 0
check offLendOnlyFreeAndPrev { only[LendOnlyFree + PrevReturned] implies keepsButTime } for 5 but 3 Db expect 1
check offNextNumberAndPrev   { only[NextNumber + PrevReturned] implies keepsButTime } for 5 but 3 Db expect 1
check offLendInOrder   { only[LendInOrder] implies keeps } for 5 but 3 Db expect 1
check offReturnInOrder { only[ReturnInOrder] implies keeps } for 5 but 3 Db expect 1
check offWritePenalty  { only[WritePenalty] implies keeps } for 5 but 3 Db expect 1

// ---- 場面があることを確かめる。無ければ、上の「違反が無い」は何も調べていない ----
run lendAgain {
  only[none] and some seen, b, a: Db, l: Loan, old: b.backs | sound[b] and constraints[b] and old.of.item = l.item and lend[seen, b, a, l]
} for 5 but 3 Db expect 1
run returnLate {
  only[none] and some seen, b, a: Db, r: Back | sound[b] and constraints[b] and #open_[b] > 1 and return[seen, b, a, r] and a.penalties != b.penalties
} for 5 but 3 Db expect 1
// 読んだ履歴では貸出中だが、もう返され、次の人が同じ蔵書を借りている。
run staleHistory {
  only[none] and some seen, b: Db, l: open_[seen], x: open_[b] | earlier[seen, b] and sound[b] and constraints[b] and x.item = l.item and x.by != l.by
} for 5 but 2 Db expect 1
