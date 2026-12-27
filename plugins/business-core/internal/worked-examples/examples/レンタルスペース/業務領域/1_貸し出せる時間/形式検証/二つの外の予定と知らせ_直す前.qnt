// 二つの外の予定が同時に書き換わるとき、条件を一つずつ外すと何が起きるか。
// 性質と捨てたものは「二つの外の予定と知らせ.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module two_calendar_entries_before {
  type Work = { busy: bool, entry: str, time: Set[int], others: Set[int] }
  pure val ENTRIES: Set[str] = Set("x", "y")
  pure val BOTH: Set[int] = Set(1, 2)
  pure val TIMES: Set[Set[int]] = Set(Set(), Set(1), Set(2))
  pure val IDLE: Work = { busy: false, entry: "x", time: Set(), others: Set() }

  var entries: str -> Set[int]    // 予定ごとの、塞いでいる時間
  var notice: Set[int]            // 最後に知らせた、重なりの時間
  var works: int -> Work

  pure def overlap(es: str -> Set[int]): Set[int] = ENTRIES.map(k => es.get(k)).flatten()
  pure def other(k: str): str = if (k == "x") "y" else "x"

  action init = all { entries' = ENTRIES.mapBy(k => Set()), notice' = Set(), works' = BOTH.mapBy(p => IDLE) }
  // 予定 k を時間 t に直す知らせを読む。
  action read(p: int, k: str, t: Set[int]): bool = all {
    not(works.get(p).busy), works' = works.set(p, { busy: true, entry: k, time: t, others: entries.get(other(k)) }),
    entries' = entries, notice' = notice,
  }
  action commitWith(p: int, told: Set[int]): bool = all {
    works.get(p).busy, works' = works.set(p, IDLE), entries' = entries.set(works.get(p).entry, works.get(p).time), notice' = told,
  }
  // 確定する時の、二つの予定の両方から、重なりを求め直して知らせる。
  action commit(p: int): bool = commitWith(p, overlap(entries.set(works.get(p).entry, works.get(p).time)))
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet k = ENTRIES.oneOf()
    nondet t = TIMES.oneOf()
    any { read(p, k, t), commit(p) }
  }
  // もう一つの予定を、読んだ時のまま使って、重なりを求める。
  action stepOtherAsRead = {
    nondet p = BOTH.oneOf()
    nondet k = ENTRIES.oneOf()
    nondet t = TIMES.oneOf()
    any { read(p, k, t), commitWith(p, works.get(p).time.union(works.get(p).others)) }
  }
  // 書き換わった予定だけを見て、重なりを知らせる。
  action stepOnlyOne = {
    nondet p = BOTH.oneOf()
    nondet k = ENTRIES.oneOf()
    nondet t = TIMES.oneOf()
    any { read(p, k, t), commitWith(p, works.get(p).time) }
  }

  val lastNoticeIsTrue = notice == overlap(entries)
}
