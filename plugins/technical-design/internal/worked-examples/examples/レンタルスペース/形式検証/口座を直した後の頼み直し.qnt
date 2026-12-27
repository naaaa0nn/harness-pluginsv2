// 振込が戻って口座を直した後、二つの処理が同時に頼み直し、前の処理が後から動き出しても、二度入金しないか。
// 確かめる決まりと、性質の名前：
//   題材の説明 RULE-24、壊れ方の FAIL-8  paidOnce、newAccountAfterReturn
//
// 頼む前に、何回目かと口座を残す。同じ支払明細の同じ回は、一つしか残せない。引き継いだ処理は、送らずに尋ねる。
// 送る処理は、残した後に止まり、後から動き出すことがある。銀行は、締め切りを過ぎた頼みを断る（REQ-7）。同じ回が二度届けば、二度とも受け付けうる。
// 口座は、初めは違っていて、貸す人がいつでも一度だけ直す。違う口座への振込は、必ず戻る。同じ知らせは、何度でも届く。
// 捨てたもの：金額と日付。締め切りは、回ごとに、過ぎたかどうかだけで表した。
//
//   quint verify "口座を直した後の頼み直し.qnt" --backend=tlc --invariants paidOnce newAccountAfterReturn
//   quint test "口座を直した後の頼み直し.qnt"
module retry_after_account_fix {
  type Try = { good: bool, holders: int, accepted: int, returned: int, closed: bool, known: str }     // known は、waiting、returned、notAccepted
  pure val BOTH: Set[int] = Set(1, 2)
  var tries: List[Try]
  var fixed: bool
  var reads: int -> int        // 頼もうとする処理が読んだ、これまでの回数。-1 は、読んでいない

  action init = all { tries' = List(), fixed' = false, reads' = BOTH.mapBy(p => -1) }
  // 初めの一回か、前の回が戻って口座が直っているか、前の回が受け付けられていなければ、頼んでよい。
  pure def mayTry(ts: List[Try], accountFixed: bool): bool = if (ts.length() == 0) true else {
    val x = ts[ts.length() - 1]
    x.known == "notAccepted" or (x.known == "returned" and accountFixed and not(x.good))
  }
  action read(p: int): bool = all { reads.get(p) < 0, mayTry(tries, fixed), reads' = reads.set(p, tries.length()), tries' = tries, fixed' = fixed }
  action addTry(p: int, allowed: bool): bool = all {
    reads.get(p) >= 0, tries.length() < 3, reads' = reads.set(p, -1), fixed' = fixed,
    tries' = if (allowed) tries.append({ good: fixed, holders: 1, accepted: 0, returned: 0, closed: false, known: "waiting" }) else tries,
  }
  // 同じ回がもう残っていれば足さない。頼んでよいかも、確定する時に読み直す。
  action plan(p: int): bool = addTry(p, reads.get(p) == tries.length() and mayTry(tries, fixed))
  action keep = all { fixed' = fixed, reads' = reads }
  action send(i: int): bool = all {
    i < tries.length(), tries[i].holders > 0, keep,
    tries' = tries.replaceAt(i, { ...tries[i], holders: tries[i].holders - 1, accepted: tries[i].accepted + (if (tries[i].closed) 0 else 1) }),
  }
  action close(i: int): bool = all { i < tries.length(), not(tries[i].closed), keep, tries' = tries.replaceAt(i, { ...tries[i], closed: true }) }
  action bounce(i: int): bool = all { i < tries.length(), not(tries[i].good), tries[i].returned < tries[i].accepted, keep, tries' = tries.replaceAt(i, { ...tries[i], returned: tries[i].accepted }) }
  // 戻ったという知らせか、締め切りの後に尋ねた答えを受け取る。
  action learn(i: int): bool = all {
    i < tries.length(), keep, tries[i].known == "waiting",
    or { tries[i].returned > 0, tries[i].closed and tries[i].accepted == 0 },
    tries' = tries.replaceAt(i, { ...tries[i], known: if (tries[i].returned > 0) "returned" else "notAccepted" }),
  }
  action fix = all { not(fixed), fixed' = true, tries' = tries, reads' = reads }
  action stutter = all { tries' = tries, keep }
  action others(p: int, i: int): bool = any { read(p), send(i), close(i), bounce(i), learn(i), fix, stutter }
  action step = {
    nondet p = BOTH.oneOf()
    nondet i = 0.to(2).oneOf()
    any { others(p, i), plan(p) }
  }

  val paidOnce = tries.foldl(0, (n, x) => n + x.accepted - x.returned) <= 1
  val newAccountAfterReturn = tries.indices().forall(i => i > 0 and tries[i - 1].known == "returned" implies tries[i].good)

  // 前件に届く例
  action first(p: int): bool = read(p).then(plan(p))
  // 戻った後に口座を直し、二つの処理が同時に頼み直す。一つだけが残る。
  run bothRetryTest = init.then(first(1)).then(send(0)).then(bounce(0)).then(learn(0)).then(fix).then(read(1)).then(read(2)).then(plan(1)).then(plan(2)).expect(tries.length() == 2 and tries[1].good)
  // 戻ったと分かる前に、貸す人が口座を直している。
  run fixedBeforeToldTest = init.then(first(1)).then(send(0)).then(fix).then(bounce(0)).then(learn(0)).then(first(1)).then(send(1)).expect(tries[1].accepted == 1)
  // 送る前に止まった処理が、締め切りの後に動き出す。
  run lateSendTest = init.then(first(1)).then(close(0)).then(learn(0)).then(first(2)).then(send(0)).then(send(1)).expect(tries[0].accepted == 0 and tries[1].accepted == 1)
}
