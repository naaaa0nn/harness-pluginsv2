// 同じ種類の発売の求めが二件重なり、その間に、退場を記録するかの変更、開催の中止、購入が入る。
// 求めa：会場とエリアA、1,000円。求めb：会場だけ、2,000円。
module release_overlap {
  type Terms = { price: int, areas: Set[str] }
  type Seen = { terms: Terms, recordsLeaving: bool }
  pure val WANTED = Map(
    "a" -> { price: 1000, areas: Set("会場", "エリアA") },
    "b" -> { price: 2000, areas: Set("会場") }
  )
  pure val REQUESTS = WANTED.keys()

  type State = {
    released: Set[Terms],       // 発売済みの条件。空なら、まだ発売していない
    recordsLeaving: bool,       // 会場で退場を記録するか
    cancelled: bool,
    waiting: str -> Set[bool],  // 確定を待つ発売。中身は、読んだ時に発売できたか
    changing: Set[bool],        // 確定を待つ設定の変更。中身は、読んだ時に変えられたか
    bought: List[Seen],         // 買った人が、買った時に見た条件と設定
    releasedAfterCancel: bool,  // 中止の後に、発売が成立した
  }
  var s: State

  action init = s' = { released: Set(), recordsLeaving: true, cancelled: false,
    waiting: REQUESTS.mapBy(_ => Set()), changing: Set(), bought: [], releasedAfterCancel: false }

  def releasable = s.released == Set() and not(s.cancelled)

  action read(r: str): bool = all {
    s.waiting.get(r) == Set(),
    s' = { ...s, waiting: s.waiting.set(r, Set(releasable)) },
  }
  // asRead が真なら、読んだ時の答えで決める。偽なら、確定する時に確かめる。
  action confirm(r: str, asRead: bool): bool = {
    nondet okAtRead = s.waiting.get(r).oneOf()
    val accepted = if (asRead) okAtRead else releasable
    s' = { ...s, waiting: s.waiting.set(r, Set()),
      released: if (accepted) Set(WANTED.get(r)) else s.released,
      releasedAfterCancel: s.releasedAfterCancel or (accepted and s.cancelled) }
  }
  action readChange = all {
    s.changing == Set(), s' = { ...s, changing: Set(s.released == Set()) },
  }
  action confirmChange(asRead: bool): bool = {
    nondet okAtRead = s.changing.oneOf()
    val accepted = if (asRead) okAtRead else s.released == Set()
    s' = { ...s, changing: Set(),
      recordsLeaving: if (accepted) not(s.recordsLeaving) else s.recordsLeaving }
  }
  action cancel = all { not(s.cancelled), s' = { ...s, cancelled: true } }
  action buy = {
    nondet terms = s.released.oneOf()
    all {
      not(s.cancelled), s.bought.length() < 2,
      s' = { ...s, bought: s.bought.append({ terms: terms, recordsLeaving: s.recordsLeaving }) },
    }
  }

  action stepWith(asRead: bool, changeAsRead: bool): bool = {
    nondet r = REQUESTS.oneOf()
    any { read(r), confirm(r, asRead), readChange, confirmChange(changeAsRead), cancel, buy, s' = s }
  }
  action step = stepWith(false, false)

  // 買った時に見た条件が、いまの条件と同じである。
  val termsKept = s.bought.indices().forall(i => s.released == Set(s.bought[i].terms))
  // 買った時に見た設定が、いまの設定と同じである。
  val settingKept = s.bought.indices().forall(i => s.bought[i].recordsLeaving == s.recordsLeaving)
  // 買った人は、求めのとおりにそろった条件を見ている。
  val termsWhole = s.bought.indices().forall(i => REQUESTS.exists(r => WANTED.get(r) == s.bought[i].terms))
  val noReleaseAfterCancel = not(s.releasedAfterCancel)

  run changedReleasedBoughtTest =
    init.then(readChange).then(confirmChange(false)).then(read("a")).then(confirm("a", false)).then(buy)
      .expect(s.bought == [{ terms: WANTED.get("a"), recordsLeaving: false }])

  run bothReadUnreleasedTest =
    init.then(read("a")).then(read("b")).then(readChange).then(confirm("a", false)).then(buy)
      .expect(s.waiting.get("b") == Set(true) and s.changing == Set(true) and s.bought.length() == 1)
      .then(confirm("b", false)).then(confirmChange(false))
      .expect(s.released == Set(WANTED.get("a")) and s.recordsLeaving)

  run cancelMeetsReleaseTest =
    init.then(read("a")).then(cancel).expect(s.waiting.get("a") == Set(true))
      .then(confirm("a", false)).expect(s.released == Set())
}
