// 口座を直した後の頼み直しが重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「口座を直した後の頼み直し.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module retry_after_account_fix_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet i = 0.to(2).oneOf()
    any { others(p, i), plan(p) }
  }

  val paidOnce = tries.foldl(0, (n, x) => n + x.accepted - x.returned) <= 1
  val newAccountAfterReturn = tries.indices().forall(i => i > 0 and tries[i - 1].known == "returned" implies tries[i].good)

  action allOf(planOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet i = 0.to(2).oneOf()
    any { others(p, i), planOf(p) }
  }
  // 頼んでよいかを、読んだ時のまま使う。
  action stepPlanAsRead = allOf(p => addTry(p, true))
  // 引き継いだ処理が、尋ねずに同じ回を送る。
  action takeOver(i: int): bool = all { i < tries.length(), tries[i].known == "waiting", tries[i].holders + tries[i].accepted < 2, keep, tries' = tries.replaceAt(i, { ...tries[i], holders: tries[i].holders + 1 }) }
  action stepTakeOverSends = {
    nondet i = 0.to(2).oneOf()
    any { step, takeOver(i) }
  }
  // 戻れば、口座が直っていなくても頼み直す。
  pure def mayTryAnyway(ts: List[Try]): bool = if (ts.length() == 0) true else ts[ts.length() - 1].known != "waiting"
  action readAnyway(p: int): bool = all { reads.get(p) < 0, mayTryAnyway(tries), reads' = reads.set(p, tries.length()), tries' = tries, fixed' = fixed }
  action stepSameAccount = {
    nondet p = BOTH.oneOf()
    nondet i = 0.to(2).oneOf()
    any { readAnyway(p), send(i), close(i), bounce(i), learn(i), fix, addTry(p, reads.get(p) == tries.length() and mayTryAnyway(tries)), stutter }
  }
}
