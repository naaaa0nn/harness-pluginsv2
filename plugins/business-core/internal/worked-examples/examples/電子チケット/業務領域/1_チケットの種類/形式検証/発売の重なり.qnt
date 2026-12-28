// 登録した種類の発売に、種類の修正、開催の日時の変更、退場の設定の変更、開催の中止、購入が重なる。
// はじめの条件は1,000円で会場とエリアA。修正は、2,000円で会場だけにする。
module release_overlap {
  type Terms = { price: int, areas: Set[str] }
  type Seen = { terms: Terms, day: int, recordsLeaving: bool }
  pure val FIRST = { price: 1000, areas: Set("会場", "エリアA") }
  pure val EDITED = { price: 2000, areas: Set("会場") }
  pure val KINDS = Set("発売", "修正", "日時", "退場")

  type State = {
    terms: Terms,               // 登録してある条件
    released: bool,
    day: int,                   // 開催の日。はじめは1、変えると2
    recordsLeaving: bool,       // 会場で退場を記録するか
    cancelled: bool,
    waiting: str -> Set[bool],  // 確定を待つ操作。中身は、読んだ時にできたか
    bought: List[Seen],         // 買った人が、買った時に見たこと
    releasedAfterCancel: bool,  // 中止の後に、発売が成立した
  }
  var s: State

  action init = s' = { terms: FIRST, released: false, day: 1, recordsLeaving: true, cancelled: false,
    waiting: KINDS.mapBy(_ => Set()), bought: [], releasedAfterCancel: false }

  // どの操作も、まだ発売していない間だけできる。発売は、中止した後にもできない。
  def allowed(k: str): bool = not(s.released) and (k == "発売" implies not(s.cancelled))

  action read(k: str): bool = all {
    s.waiting.get(k) == Set(),
    s' = { ...s, waiting: s.waiting.set(k, Set(allowed(k))) },
  }
  // asRead に入る操作は、読んだ時の答えで決める。ほかは、確定する時に確かめる。
  action confirm(k: str, asRead: Set[str]): bool = {
    nondet okAtRead = s.waiting.get(k).oneOf()
    val ok = if (asRead.contains(k)) okAtRead else allowed(k)
    val rest = { ...s, waiting: s.waiting.set(k, Set()) }
    s' = if (not(ok)) rest
      else if (k == "発売") { ...rest, released: true, releasedAfterCancel: s.releasedAfterCancel or s.cancelled }
      else if (k == "修正") { ...rest, terms: EDITED }
      else if (k == "日時") { ...rest, day: 2 }
      else { ...rest, recordsLeaving: not(s.recordsLeaving) }
  }
  action cancel = all { not(s.cancelled), s' = { ...s, cancelled: true } }
  action buy = all {
    s.released, not(s.cancelled), s.bought.length() < 2,
    s' = { ...s, bought: s.bought.append({ terms: s.terms, day: s.day, recordsLeaving: s.recordsLeaving }) },
  }

  action stepWith(asRead: Set[str]): bool = {
    nondet k = KINDS.oneOf()
    any { read(k), confirm(k, asRead), cancel, buy, s' = s }
  }
  action step = stepWith(Set())

  def kept(same: Seen => bool): bool = s.bought.indices().forall(i => same(s.bought[i]))
  // 買った時に見た条件、日、退場の設定が、いまと同じである。
  val termsKept = kept(b => b.terms == s.terms)
  val dayKept = kept(b => b.day == s.day)
  val settingKept = kept(b => b.recordsLeaving == s.recordsLeaving)
  // 買った人が見た条件は、主催者が決めた組のどちらかである。
  val termsWhole = kept(b => Set(FIRST, EDITED).contains(b.terms))
  val noReleaseAfterCancel = not(s.releasedAfterCancel)

  action done(k: str): bool = read(k).then(confirm(k, Set()))
  run changedReleasedBoughtTest =
    init.then(done("修正")).then(done("日時")).then(done("退場")).then(done("発売")).then(buy)
      .expect(s.bought == [{ terms: EDITED, day: 2, recordsLeaving: false }])
  run allReadUnreleasedTest =
    init.then(read("発売")).then(read("修正")).then(read("日時")).then(read("退場"))
      .then(confirm("発売", Set())).then(buy)
      .expect(Set("修正", "日時", "退場").forall(k => s.waiting.get(k) == Set(true)))
      .then(confirm("修正", Set())).then(confirm("日時", Set())).then(confirm("退場", Set()))
      .expect(s.terms == FIRST and s.day == 1 and s.recordsLeaving)
  run cancelMeetsReleaseTest =
    init.then(read("発売")).then(cancel).expect(s.waiting.get("発売") == Set(true))
      .then(confirm("発売", Set())).expect(not(s.released))
}
