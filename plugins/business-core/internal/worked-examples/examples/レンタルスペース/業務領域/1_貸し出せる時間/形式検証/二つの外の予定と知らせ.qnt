// 二つの外の予定が同じ予約に重なり、同時に書き換わっても、最後に知らせた重なりが、いまの重なりと同じか。
// 確かめる決まりと、性質の名前：
//   貸し出せる時間の業務知識 状態不変条件3「塞いでいる外の予定と重なる予約は、貸す人と「予約の約束」に知らせてある」  lastNoticeIsTrue
//   貸し出せる時間の業務知識「塞いでいる時間」、「予定で塞がないと答える」                                          answersStayApart
//
// 予約は、時間1と2を押さえている。予定ごとに、時間1か2を塞ぐか、消えている。書き換えの順は、予定ごとに守られるとした。
// 書き換えと、貸す人の答えは、読む一歩と確定する一歩に分け、二つまで重なる。
// 捨てたもの：書き換えの届く順の入れ替わり（「外の予定の書き換えと答え.qnt」で調べる）、求めの確定（「時間の求めと外の予定の重なり.qnt」で調べる）。
//
//   quint verify "二つの外の予定と知らせ.qnt" --backend=tlc --invariants lastNoticeIsTrue answersStayApart
//   quint test "二つの外の予定と知らせ.qnt"
module two_calendar_entries {
  type Entry = { time: Set[int], open: bool }                                   // open は、塞がないと答えた
  type Work = { busy: bool, entry: str, answer: bool, time: Set[int], others: Set[int] }
  pure val ENTRIES: Set[str] = Set("x", "y")
  pure val BOTH: Set[int] = Set(1, 2)
  pure val TIMES: Set[Set[int]] = Set(Set(), Set(1), Set(2))
  pure val IDLE: Work = { busy: false, entry: "x", answer: false, time: Set(), others: Set() }

  var entries: str -> Entry
  var notice: Set[int]            // 最後に知らせた、重なりの時間
  var works: int -> Work
  var asked: str -> bool          // 貸す人が、いまの時間を見て、塞がないと答えた（検査のためだけに持つ）

  pure def blocked(e: Entry): Set[int] = if (e.open) Set() else e.time
  pure def overlap(es: str -> Entry): Set[int] = ENTRIES.map(k => blocked(es.get(k))).flatten()
  pure def other(k: str): str = if (k == "x") "y" else "x"

  action init = all {
    entries' = ENTRIES.mapBy(k => { time: Set(), open: false }), notice' = Set(), works' = BOTH.mapBy(p => IDLE), asked' = ENTRIES.mapBy(k => false),
  }
  // answer が真なら、貸す人が見ていた時間への「塞がない」という答え。偽なら、時間 t への書き換え。
  action read(p: int, k: str, answer: bool, t: Set[int]): bool = all {
    not(works.get(p).busy), answer implies blocked(entries.get(k)) != Set(),
    works' = works.set(p, { busy: true, entry: k, answer: answer, time: if (answer) entries.get(k).time else t, others: blocked(entries.get(other(k))) }),
    entries' = entries, notice' = notice, asked' = asked,
  }
  pure def after(es: str -> Entry, w: Work): str -> Entry = {
    val e = es.get(w.entry)
    if (w.answer) { if (e.time == w.time) es.set(w.entry, { ...e, open: true }) else es }
    else es.set(w.entry, { time: w.time, open: e.open and e.time == w.time })
  }
  action commitWith(p: int, newEntries: str -> Entry, told: Set[int]): bool = {
    val w = works.get(p)
    val same = entries.get(w.entry).time == w.time
    all {
      w.busy, works' = works.set(p, IDLE), entries' = newEntries, notice' = told,
      asked' = asked.set(w.entry, if (w.answer) asked.get(w.entry) or same else asked.get(w.entry) and same),
    }
  }
  // 確定する時の、二つの予定の両方から、重なりを求め直して知らせる。
  action commit(p: int): bool = commitWith(p, after(entries, works.get(p)), overlap(after(entries, works.get(p))))
  action step = {
    nondet p = BOTH.oneOf()
    nondet k = ENTRIES.oneOf()
    nondet a = Set(true, false).oneOf()
    nondet t = TIMES.oneOf()
    any { read(p, k, a, t), commit(p) }
  }

  val lastNoticeIsTrue = notice == overlap(entries)
  // 塞がない扱いになるのは、貸す人が、その予定のいまの時間に答えたものだけである。
  val answersStayApart = ENTRIES.forall(k => entries.get(k).open implies asked.get(k))

  // 前件に届く例
  action arrives(p: int, k: str, t: Set[int]): bool = read(p, k, false, t).then(commit(p))
  // 二件のうち一件だけが消えても、残る重なりを知らせる。
  run oneRemainsTest = init.then(arrives(1, "x", Set(1))).then(arrives(1, "y", Set(1))).then(arrives(1, "x", Set())).expect(notice == Set(1))
  // 二つの予定が、互いを知らずに読んでから、続けて確定する。
  run bothReadFirstTest = init.then(read(1, "x", false, Set(1))).then(read(2, "y", false, Set(2))).then(commit(1)).then(commit(2)).expect(notice == Set(1, 2))
  // 答えている間に、その予定の時間が変わる。答えは使わない。
  run movedWhileAnsweringTest = init.then(arrives(1, "x", Set(1))).then(read(1, "x", true, Set())).then(arrives(2, "x", Set(2))).then(commit(1)).expect(notice == Set(2))
}
