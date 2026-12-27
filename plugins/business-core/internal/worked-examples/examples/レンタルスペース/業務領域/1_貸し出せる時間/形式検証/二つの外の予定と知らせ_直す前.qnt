// 二つの外の予定が同時に書き換わるとき、条件を一つずつ外すと何が起きるか。
// 性質、前提、捨てたものは「二つの外の予定と知らせ.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module two_calendar_entries_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet k = ENTRIES.oneOf()
    nondet a = Set(true, false).oneOf()
    nondet t = TIMES.oneOf()
    any { read(p, k, a, t), commit(p) }
  }

  val lastNoticeIsTrue = notice == overlap(entries)
  // 塞がない扱いになるのは、貸す人が、その予定のいまの時間に答えたものだけである。
  val answersStayApart = ENTRIES.forall(k => entries.get(k).open implies asked.get(k))

  action allOf(commitOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet k = ENTRIES.oneOf()
    nondet a = Set(true, false).oneOf()
    nondet t = TIMES.oneOf()
    any { read(p, k, a, t), commitOf(p) }
  }
  pure def own(es: str -> Entry, w: Work): Set[int] = blocked(after(es, w).get(w.entry))
  // もう一つの予定を、読んだ時のまま使って、重なりを求める。
  action stepOtherAsRead = allOf(p => commitWith(p, after(entries, works.get(p)), own(entries, works.get(p)).union(works.get(p).others)))
  // 書き換わった予定だけを見て、重なりを知らせる。
  action stepOnlyOne = allOf(p => commitWith(p, after(entries, works.get(p)), own(entries, works.get(p))))
  // 一つの予定への「塞がない」を、同じ時間のほかの予定にも当てる。
  pure def spread(es: str -> Entry, w: Work): str -> Entry = {
    val o = other(w.entry)
    if (w.answer and es.get(o).time == w.time) es.set(o, { ...es.get(o), open: true }) else es
  }
  action stepAnswerBoth = allOf(p => commitWith(p, spread(after(entries, works.get(p)), works.get(p)), overlap(spread(after(entries, works.get(p)), works.get(p)))))
}
