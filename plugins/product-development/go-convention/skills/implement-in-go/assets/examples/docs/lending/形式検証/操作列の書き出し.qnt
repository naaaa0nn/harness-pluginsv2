// Go のテストで再生する操作列を書き出す。操作は重ねず、確定した順に並べる。
// 決まりは 同時の貸出と返却.qnt のものをそのまま使い、ここでは足さない。
module traces {
  import lending.* from "./同時の貸出と返却"

  action initTrace = { nondet a = Set(8, 9, 10).oneOf() start(Set(), a) }
  action returnNow(i: int): bool = {
    val seen = loanOf(i)
    settleReturn(1, i, seen, seen)
  }
  action stepTrace = {
    nondet m = members.oneOf()
    nondet i = items.oneOf()
    any { settleBorrow(1, m, i, count(m), isFree(i)), returnNow(i) }
  }
}
