// Go のテストで再生する操作列を書き出す。貸出機は一台だけなので、操作は重ならない。
// 決まりは 同時の貸出と返却.qnt のものをそのまま使い、ここでは足さない。
module traces {
  import lending.* from "./同時の貸出と返却"

  action initTrace = { nondet a = Set(8, 9, 10).oneOf() start(Set(), Set(1), a, true) }
  action stepTrace = {
    nondet m = members.oneOf()
    nondet i = items.oneOf()
    val lent = loans.filter(x => x.item == i).map(x => x.id)
    nondet l = (if (lent == Set()) Set(0) else lent).oneOf()
    // 日は、操作の途中では進めない。先に二件貸し、延滞が起きるようにする。
    any { receiveBorrow(1, m, i), receiveReturn(1, i, l), proceed(1), all { work.get(1) == idle, loans.size() >= 2, nextDay } }
  }
}
