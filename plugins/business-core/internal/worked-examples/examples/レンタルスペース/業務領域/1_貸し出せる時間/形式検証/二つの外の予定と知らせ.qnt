// 二つの外の予定が同じ予約に重なり、同時に書き換わっても、最後に知らせた重なりが、いまの重なりと同じか。
// 確かめる決まりと、性質の名前：
//   貸し出せる時間の業務知識 状態不変条件3「塞いでいる外の予定と重なる予約は、貸す人と「予約の約束」に知らせてある」  lastNoticeIsTrue
//
// 予約は、時間1と2を押さえている。予定ごとに、時間1か2を塞ぐか、消えている。
// 書き換えは、読む一歩と確定する一歩に分け、二つまで重なる。
// 捨てたもの：書いた順と届く順の違い（技術設計の「予定表の取り込み.qnt」で調べる）、求めの確定（「時間の求めと外の予定の重なり.qnt」で調べる）。
module two_calendar_entries {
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
  action step = {
    nondet p = BOTH.oneOf()
    nondet k = ENTRIES.oneOf()
    nondet t = TIMES.oneOf()
    any { read(p, k, t), commit(p) }
  }

  val lastNoticeIsTrue = notice == overlap(entries)

  // 前件に届く例
  action arrives(p: int, k: str, t: Set[int]): bool = read(p, k, t).then(commit(p))
  // 二件のうち一件だけが消えても、残る重なりを知らせる。
  run oneRemainsTest = init.then(arrives(1, "x", Set(1))).then(arrives(1, "y", Set(1))).then(arrives(1, "x", Set())).expect(notice == Set(1))
  // 二つの予定が、互いを知らずに読んでから、続けて確定する。
  run bothReadFirstTest = init.then(read(1, "x", Set(1))).then(read(2, "y", Set(2))).then(commit(1)).then(commit(2)).expect(notice == Set(1, 2))
}
