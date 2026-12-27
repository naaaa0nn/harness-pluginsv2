// 期限切れと新しい申込みが重なるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「期限切れと次の申込みの番号.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module notice_numbers_before {
  type Notice = { no: int, hold: bool, id: int }
  type Request = { state: str, due: int }
  type Work = { busy: bool, submit: bool, id: int, last: int }
  pure val PEOPLE: Set[int] = 1.to(3)
  pure val BOTH: Set[int] = Set(1, 2)
  pure val WAIT: int = 2
  pure val LATEST: int = 5
  pure val IDLE: Work = { busy: false, submit: false, id: 0, last: 0 }

  var now: int
  var requests: int -> Request
  var notices: List[Notice]     // 確定した順の、押さえる求めと手放す知らせ
  var works: int -> Work
  var falseRefusal: bool        // 待っている人も成立した人もいないのに断った（検査のためだけに持つ）

  action init = all {
    now' = 0, requests' = PEOPLE.mapBy(i => { state: "none", due: 0 }), notices' = List(), works' = BOTH.mapBy(p => IDLE), falseRefusal' = false,
  }
  // 番号の順に処理した後に、時間を押さえている人。
  pure def holders(ns: List[Notice]): Set[int] = ns.foldl(Set(), (h, n) => if (not(n.hold)) h.exclude(Set(n.id)) else if (h == Set()) Set(n.id) else h)
  pure def overdue(rs: int -> Request, t: int): Set[int] = PEOPLE.filter(i => rs.get(i).state == "waiting" and rs.get(i).due <= t)

  action read(p: int, submit: bool, id: int): bool = all {
    not(works.get(p).busy), requests.get(id).state == (if (submit) "none" else "waiting"),
    works' = works.set(p, { busy: true, submit: submit, id: id, last: notices.length() }),
    now' = now, requests' = requests, notices' = notices, falseRefusal' = falseRefusal,
  }
  // last は、最後に付いている番号。ended は、先に終わらせて手放す申込み。
  action submitWith(p: int, last: int, ended: Set[int]): bool = {
    val w = works.get(p)
    val freed = [1, 2, 3].foldl(List(), (l, i) => if (i.in(ended)) l.append({ no: last + l.length() + 1, hold: false, id: i }) else l)
    val before = notices.concat(freed)
    val taken = holders(before) != Set()
    val alive = PEOPLE.exists(i => requests.get(i).state == "agreed" or (requests.get(i).state == "waiting" and now < requests.get(i).due))
    all {
      w.busy, w.submit, works' = works.set(p, IDLE), now' = now,
      if (requests.get(w.id).state != "none") all { requests' = requests, notices' = notices, falseRefusal' = falseRefusal }
      else all {
        notices' = before.append({ no: last + freed.length() + 1, hold: true, id: w.id }),
        requests' = PEOPLE.mapBy(i => if (i == w.id) { state: if (taken) "refused" else "waiting", due: now + WAIT }
                                      else if (i.in(ended)) { ...requests.get(i), state: "ended" } else requests.get(i)),
        falseRefusal' = (falseRefusal or (taken and not(alive))),
      },
    }
  }
  action expireWith(p: int, last: int): bool = {
    val w = works.get(p)
    all {
      w.busy, not(w.submit), works' = works.set(p, IDLE), now' = now, falseRefusal' = falseRefusal,
      if (w.id.in(overdue(requests, now))) all {
        requests' = requests.set(w.id, { ...requests.get(w.id), state: "ended" }), notices' = notices.append({ no: last + 1, hold: false, id: w.id }),
      } else all { requests' = requests, notices' = notices },
    }
  }
  action submit(p: int): bool = submitWith(p, notices.length(), overdue(requests, now))
  action expire(p: int): bool = expireWith(p, notices.length())
  action approve(id: int): bool = all {
    requests.get(id).state == "waiting", now < requests.get(id).due, requests' = requests.set(id, { ...requests.get(id), state: "agreed" }),
    notices' = notices, works' = works, now' = now, falseRefusal' = falseRefusal,
  }
  // 取り下げるか、断る。
  action withdraw(id: int): bool = all {
    requests.get(id).state == "waiting", now < requests.get(id).due, requests' = requests.set(id, { ...requests.get(id), state: "ended" }),
    notices' = notices.append({ no: notices.length() + 1, hold: false, id: id }), works' = works, now' = now, falseRefusal' = falseRefusal,
  }
  action tick = all { now < LATEST, now' = now + 1, requests' = requests, notices' = notices, works' = works, falseRefusal' = falseRefusal }
  action stutter = all { now' = now, requests' = requests, notices' = notices, works' = works, falseRefusal' = falseRefusal }
  action others(p: int, s: bool, id: int): bool = any { read(p, s, id), approve(id), withdraw(id), tick, stutter }
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet s = Set(true, false).oneOf()
    nondet id = PEOPLE.oneOf()
    any { others(p, s, id), submit(p), expire(p) }
  }

  val numbersOneByOne = notices.indices().forall(i => notices[i].no == i + 1)
  val noFalseRefusal = not(falseRefusal)

  action allOf(submitOf: int => bool, expireOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet s = Set(true, false).oneOf()
    nondet id = PEOPLE.oneOf()
    any { others(p, s, id), submitOf(p), expireOf(p) }
  }
  // 最後の番号を、読んだ時のまま使う。
  action stepNumberAsRead = allOf(p => submitWith(p, works.get(p).last, overdue(requests, now)), p => expireWith(p, works.get(p).last))
  // 期限の来た申込みを終わらせずに、新しい申込みの番号を付ける。
  action stepSubmitFirst = allOf(p => submitWith(p, notices.length(), Set()), p => expire(p))
  // 期限ちょうどの申込みを、まだ待っているとみなす。
  action stepAliveAtDeadline = allOf(p => submitWith(p, notices.length(), overdue(requests, now - 1)), p => expire(p))
}
