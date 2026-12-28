// 登録した種類の発売に、同じ種類の修正と削除、開催の日時の変更、開催の中止が重なる。
// 検証する資料：チケットの種類の抽象モデル。注記の I、A、O、P は、その資料の記号である。
// はじめの条件は1,000円で会場とエリアA。修正は、2,000円で会場だけにする。日時は、はじめは決まっていない。
module release_overlap {
  type Terms = { price: int, areas: Set[str] }
  pure val FIRST = { price: 1000, areas: Set("会場", "エリアA") }
  pure val EDITED = { price: 2000, areas: Set("会場") }
  pure val KINDS = Set("発売", "修正", "削除", "日時")

  type State = {
    registered: bool,           // 種類が登録されているか
    terms: Terms,               // 登録してある条件
    day: int,                   // 開催の日時。0は、まだ決まっていない。決めると1、変えると2
    released: Set[{ terms: Terms, day: int }],  // 発売した時の条件と日時。発売する前は空
    cancelled: bool,
    waiting: str -> Set[bool],  // 確定を待つ操作。中身は、読んだ時にできたか
    releasedAfterCancel: bool,  // 検査用。中止の後に、発売が成立した
    refusedThoughOk: bool,      // 検査用。条件がそろっているのに断った
    acceptedThoughNot: bool,    // 検査用。条件が欠けているのに成立した
  }
  var s: State

  action init = s' = { registered: true, terms: FIRST, day: 0, released: Set(), cancelled: false,
    waiting: KINDS.mapBy(_ => Set()), releasedAfterCancel: false, refusedThoughOk: false, acceptedThoughNot: false }

  // O1〜O4 の事前条件のうち、ほかの操作で変わるもの。
  def allowed(k: str): bool = and {
    s.released == Set(),
    k != "日時" implies s.registered,
    k == "発売" implies (s.day > 0 and not(s.cancelled)),
  }
  action read(k: str): bool = all {
    s.waiting.get(k) == Set(), s' = { ...s, waiting: s.waiting.set(k, Set(allowed(k))) },
  }
  // asRead に入る操作は、読んだ時の答えで決める。ほかは、確定する時に確かめる（P2）。
  action confirm(k: str, asRead: Set[str]): bool = {
    nondet okAtRead = s.waiting.get(k).oneOf()
    val ok = if (asRead.contains(k)) okAtRead else allowed(k)
    val rest = { ...s, waiting: s.waiting.set(k, Set()), refusedThoughOk: s.refusedThoughOk or (allowed(k) and not(ok)),
      acceptedThoughNot: s.acceptedThoughNot or (ok and not(allowed(k))) }
    s' = if (not(ok)) rest
      else if (k == "発売") { ...rest, released: Set({ terms: s.terms, day: s.day }),
        releasedAfterCancel: s.releasedAfterCancel or s.cancelled }
      else if (k == "修正") { ...rest, terms: EDITED }
      else if (k == "削除") { ...rest, registered: false }
      else { ...rest, day: if (s.day == 0) 1 else 2 }
  }
  // O5 開催を中止する。
  action cancel = all { not(s.cancelled), s' = { ...s, cancelled: true } }

  action stepWith(asRead: Set[str]): bool = {
    nondet k = KINDS.oneOf()
    any { read(k), confirm(k, asRead), cancel, s' = s }
  }
  action step = stepWith(Set())

  // I1 発売した種類の条件と、開催の日時は、発売した時と同じで、種類は消えない。
  val termsKept = s.released.forall(r => s.registered and r.terms == s.terms)
  val dayKept = s.released.forall(r => r.day == s.day)
  // I2 発売した時の条件は、主催者が決めた組のどちらかで、日時は決まっている。
  val termsWhole = s.released.forall(r => Set(FIRST, EDITED).contains(r.terms) and r.day > 0)
  // I5 中止の後に、発売は成立しない。
  val noReleaseAfterCancel = not(s.releasedAfterCancel)
  // A1 条件がそろえば断らない。A2 条件が欠ければ成立させない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val refusedWhenNot = not(s.acceptedThoughNot)

  action done(k: str): bool = read(k).then(confirm(k, Set()))
  run changedThenReleasedTest =
    init.then(done("日時")).then(done("修正")).then(done("日時")).then(done("発売"))
      .expect(s.released == Set({ terms: EDITED, day: 2 }))
  // 発売の直前に条件が直されたら、発売した時点の条件で売る。
  run editMeetsReleaseTest =
    init.then(done("日時")).then(read("発売")).then(done("修正")).then(confirm("発売", Set()))
      .expect(s.released == Set({ terms: EDITED, day: 1 }))
  run allReadUnreleasedTest =
    init.then(done("日時")).then(read("発売")).then(read("修正")).then(read("削除")).then(read("日時"))
      .then(confirm("発売", Set()))
      .expect(Set("修正", "削除", "日時").forall(k => s.waiting.get(k) == Set(true)))
      .then(confirm("修正", Set())).then(confirm("削除", Set())).then(confirm("日時", Set()))
      .expect(s.registered and s.terms == FIRST and s.day == 1)
  run cancelMeetsReleaseTest =
    init.then(done("日時")).then(read("発売")).then(cancel).expect(s.waiting.get("発売") == Set(true))
      .then(confirm("発売", Set())).expect(s.released == Set())
  run datesDecidedMeanwhileTest =
    init.then(read("発売")).expect(s.waiting.get("発売") == Set(false)).then(done("日時"))
      .then(confirm("発売", Set())).expect(s.released != Set())
}
