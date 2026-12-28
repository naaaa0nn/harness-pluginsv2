// 同じ部屋に、重なる二つの要求が来る。a は予約の申込み、b は予約の申込みか、貸さない時間の指定である。
// b は、a の利用時間が終わる時刻から始まるので、a の清掃時間に重なる。
// busy：確定した要求。空なら、部屋は空いている。seen：確定する前に、空いていると確かめた要求。
module RoomConflict {
  var busy: Set[str]
  var seen: Set[str]

  action init = all { busy' = Set(), seen' = Set() }

  action preview(id: str): bool = all {
    busy == Set(),
    busy' = busy,
    seen' = seen.union(Set(id)),
  }

  action commit(id: str, recheck: bool): bool = all {
    seen.contains(id),
    if (recheck) busy == Set() else not(busy.contains(id)),
    busy' = busy.union(Set(id)),
    seen' = seen,
  }

  action idle = all { busy' = busy, seen' = seen }

  action step = any {
    preview("a"), preview("b"),
    commit("a", false), commit("b", false),
    idle,
  }

  val noOverlap = busy.size() <= 1

  run bookedTest = init.then(preview("a")).then(commit("a", true))
    .expect(busy == Set("a"))
  run competingTest = init.then(preview("a")).then(preview("b"))
    .then(commit("a", true)).expect(seen.contains("b") and busy == Set("a"))
}
