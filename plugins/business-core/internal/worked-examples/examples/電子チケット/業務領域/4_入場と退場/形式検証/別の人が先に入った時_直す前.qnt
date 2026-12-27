// 別の人に先に入られた持ち主を、残りの回数まで入れられるか（直す前）。
// 状態、操作、性質の意味は「別の人が先に入った時.qnt」と同じである。別の人だったと決めた後の数え方だけが違う三つの案を並べる。
//
//   quint run "別の人が先に入った時_直す前.qnt" --main=counts_all --invariant=holderNeverRefused
//     → 違反。別の人の入場も数えると、残りのある持ち主が断られる。
//   quint run "別の人が先に入った時_直す前.qnt" --main=skips_count --invariant=holderWithinListed
//     → 違反。一度決めたら残りを確かめないと、持ち主が残りより多く入る。
//   quint run "別の人が先に入った時_直す前.qnt" --main=deletes_entry --invariant=entriesKept
//     → 違反。遷移制約。先の入場を消すと、人が入った記録が無くなる。
module counts_all {
  var listed: int            // 名簿の残りの回数
  var log: List[str]         // 入場の記録。値は、本当に入った人（"holder" か "other"）
  var decided: Set[int]      // 別の人だったと窓口係が決めた入場の番号
  var holderIn: bool         // 持ち主が、本当に中にいるか
  var refused: bool          // 正しく決めた後に、残りのある持ち主を断ったことがある
  var was: List[str]         // 一つ前の、入場の記録

  def others(l: List[str]): int = l.indices().filter(i => l[i] == "other").size()
  def holders(l: List[str]): int = length(l) - others(l)
  def left: int = listed - length(log)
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
}

module skips_count {
  var listed: int            // 名簿の残りの回数
  var log: List[str]         // 入場の記録。値は、本当に入った人（"holder" か "other"）
  var decided: Set[int]      // 別の人だったと窓口係が決めた入場の番号
  var holderIn: bool         // 持ち主が、本当に中にいるか
  var refused: bool          // 正しく決めた後に、残りのある持ち主を断ったことがある
  var was: List[str]         // 一つ前の、入場の記録

  def others(l: List[str]): int = l.indices().filter(i => l[i] == "other").size()
  def holders(l: List[str]): int = length(l) - others(l)
  def left: int = if (decided.size() > 0) 1 else listed - length(log)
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
}

module deletes_entry {
  var listed: int            // 名簿の残りの回数
  var log: List[str]         // 入場の記録。値は、本当に入った人（"holder" か "other"）
  var decided: Set[int]      // 別の人だったと窓口係が決めた入場の番号
  var holderIn: bool         // 持ち主が、本当に中にいるか
  var refused: bool          // 正しく決めた後に、残りのある持ち主を断ったことがある
  var was: List[str]         // 一つ前の、入場の記録

  def others(l: List[str]): int = l.indices().filter(i => l[i] == "other").size()
  def holders(l: List[str]): int = length(l) - others(l)
  def left: int = listed - length(log)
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
    all { log[i] == "other", not(i.in(decided)), decided' = decided, log' = log.indices().fold(List(), (l, k) => if (k == i) l else l.append(log[k])), holderIn' = holderIn, refused' = refused, was' = log, listed' = listed }
  }
  action step = any { otherEnters, holderComes, holderLeaves, decide }

  val holderWithinListed = holders(log) <= listed
  val holderNeverRefused = not(refused)
  val entriesKept = length(log) >= length(was) and was.indices().forall(i => log[i] == was[i])
}
