// 別の人に先に入られた持ち主を、残りの回数まで入れられるか（直した後）。
// 確かめる決まりと、性質の名前：
//   運営が探して入れる、BDD-GATE-ADMISSION-028（業務知識）      holderNeverRefused
//   この入口での残り、状態不変条件1（業務知識）                  holderWithinListed
//   遷移制約「成立した入場は、消さず、変えない」（業務知識）      entriesKept
// 捨てたもの：時刻、中の人数、ほかの入口。窓口係は、持ち主の入場を別の人のものと見誤らないとする。
//
//   quint verify "別の人が先に入った時.qnt" --backend=tlc --invariants holderWithinListed holderNeverRefused entriesKept → 違反なし
//   quint test "別の人が先に入った時.qnt"                                                       → 前件に届く例
module other_first {
  var listed: int            // 名簿の残りの回数
  var log: List[str]         // 入場の記録。値は、本当に入った人（"holder" か "other"）
  var decided: Set[int]      // 別の人だったと窓口係が決めた入場の番号
  var holderIn: bool         // 持ち主が、本当に中にいるか
  var refused: bool          // 正しく決めた後に、残りのある持ち主を断ったことがある
  var was: List[str]         // 一つ前の、入場の記録

  def others(l: List[str]): int = l.indices().filter(i => l[i] == "other").size()
  def holders(l: List[str]): int = length(l) - others(l)
  def left: int = listed - length(log) + decided.size()
  // 別の人の入場を、すべて別の人だったと決め終えている。
  def allDecided: bool = log.indices().filter(i => log[i] == "other").subseteq(decided)

  action init = { nondet n = Set(1, 2).oneOf() initWith(n) }
  action initWith(n: int): bool = all { listed' = n, log' = List(), decided' = Set(), holderIn' = false, refused' = false, was' = List() }
  // 別の人が、顔の照合の漏れで入る。
  action otherEnters = all {
    not(holderIn), left > 0, others(log) < 2, log' = log.append("other"),
    decided' = decided, holderIn' = holderIn, refused' = refused, was' = log, listed' = listed,
  }
  // 持ち主が入口に立つ。残りがあれば入り、無ければ断られる。
  action holderComes = all {
    not(holderIn),
    log' = if (left > 0) log.append("holder") else log, holderIn' = left > 0,
    refused' = (refused or (left <= 0 and allDecided and holdersNow < listed)),
    decided' = decided, was' = log, listed' = listed,
  }
  def holdersNow: int = holders(log)
  action holderLeaves = all { holderIn, holderIn' = false, log' = log, decided' = decided, refused' = refused, was' = log, listed' = listed }
  // 窓口係が、一件の入場を、別の人だったと決める。
  action decide = {
    nondet i = log.indices().oneOf()
    all { log[i] == "other", not(i.in(decided)), decided' = decided.union(Set(i)), log' = log, holderIn' = holderIn, refused' = refused, was' = log, listed' = listed }
  }
  action step = any { otherEnters, holderComes, holderLeaves, decide }

  val holderWithinListed = holders(log) <= listed
  val holderNeverRefused = not(refused)
  val entriesKept = length(log) >= length(was) and was.indices().forall(i => log[i] == was[i])

  run otherThenHolderTest =
    initWith(1).then(otherEnters).expect(left == 0).then(decide).expect(left == 1).then(holderComes).expect(holderIn and length(log) == 2 and left == 0)
  run usedUpTest =
    initWith(1).then(holderComes).then(holderLeaves).then(holderComes).expect(not(holderIn) and length(log) == 1 and not(refused))
}
