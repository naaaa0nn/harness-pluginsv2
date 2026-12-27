// 期限切れと新しい申込みが重なっても、知らせに付ける番号が重ならず、もう待っていない人のために次の人を断らないか。
// 確かめる決まりと、性質の名前：
//   予約の約束の永続化「時間の知らせには部屋ごとに受け付けた順の番号を付ける」、BDD-BOOKING-AGREEMENT-035  numbersOneByOne
//   申込みと成立の業務知識「出来事の順序」、「有効期間」                                                  noFalseRefusal
//
// 三人が、同じ部屋の同じ時間を申し込む。返事の期限は、受け付けてから2の後である。期限ちょうどは、過ぎたものとする。
// 申込みと期限切れは、読む一歩と確定する一歩に分けた。二つまで重なる。受け付けた時刻は、確定する時に付ける。
// 捨てたもの：代金と枠。押さえられたかの答えはすぐ届くとした。答えの遅れは、業務連携の側で調べる。
//
//   quint verify "期限切れと次の申込みの番号.qnt" --backend=tlc --invariants numbersOneByOne noFalseRefusal
//   quint test "期限切れと次の申込みの番号.qnt"
module notice_numbers {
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
  action step = {
    nondet p = BOTH.oneOf()
    nondet s = Set(true, false).oneOf()
    nondet id = PEOPLE.oneOf()
    any { others(p, s, id), submit(p), expire(p) }
  }

  val numbersOneByOne = notices.indices().forall(i => notices[i].no == i + 1)
  val noFalseRefusal = not(falseRefusal)

  // 前件に届く例
  action submits(id: int): bool = read(1, true, id).then(submit(1))
  // 期限切れの判定が読んだ後に、次の人の申込みが確定する。期限切れは、先の番号で一度だけ残る（BDD-BOOKING-AGREEMENT-035）。
  run crossedTest = init.then(submits(1)).then(tick).then(tick).then(read(1, false, 1)).then(read(2, true, 2)).then(submit(2))
    .expect(requests.get(2).state == "waiting" and notices.length() == 3).then(expire(1)).expect(notices.length() == 3)
  // 期限の直前なら、まだ待っている人がいるので断る。
  run beforeDeadlineTest = init.then(submits(1)).then(tick).then(submits(2)).expect(requests.get(2).state == "refused")
  // 三人が続けて申し込み、二人が続けて期限切れになる。
  run threeInRowTest = init.then(submits(1)).then(tick).then(tick).then(submits(2)).then(tick).then(tick).then(submits(3))
    .expect(requests.get(3).state == "waiting" and notices.length() == 5)
}
