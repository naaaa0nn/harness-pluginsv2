// 登録したチケット種別の発売に、同じチケット種別の修正と削除、開催の日時の変更、開催の中止、販売期間の終了時刻が重なる。
// 検証する資料：チケット種別の抽象モデル。注記の I、A、O、P は、その資料の記号である。
// はじめの条件は1,000円で会場とエリアA。修正は、2,000円で会場だけにする。日時は、はじめは決まっていない。
// 終わった操作は何度でも依頼できるので、同じ依頼が二度届く場合も含む。
module release_overlap {
  type Terms = { price: int, areas: Set[str] }
  pure val FIRST = { price: 1000, areas: Set("会場", "エリアA") }
  pure val EDITED = { price: 2000, areas: Set("会場") }
  pure val KINDS = Set("発売", "修正", "削除", "日時")

  // terms と day は、発売では主催者が見た発売内容、修正と日時では依頼した値である。
  type Request = { terms: Terms, day: int, okAtRead: bool }
  type State = {
    registered: bool,           // チケット種別が登録されているか
    terms: Terms,               // 登録してある条件
    day: int,                   // 開催の日時。0は、まだ決まっていない。決めると1、変えると2
    clock: int,                 // 今の時刻。日時が d の開催の販売期間は、時刻 d に終わる
    released: Set[{ terms: Terms, day: int, at: int }],  // 発売した時の条件と日時と時刻。発売する前は空
    firstRelease: Set[{ terms: Terms, day: int, at: int }],  // 検査用。最初に発売した時の記録
    cancelled: bool,
    waiting: str -> Set[Request],  // 確定を待つ操作
    releasedAfterCancel: bool,  // 検査用。中止の後に、発売が成立した
    releasedLate: bool,         // 検査用。販売期間が終わった後に、発売が成立した
    releasedUnseen: bool,       // 検査用。主催者が見ていない内容で、発売が成立した
    refusedThoughOk: bool,      // 検査用。条件がそろっているのに断った
    acceptedThoughNot: bool,    // 検査用。条件が欠けているのに成立した
    refusedThoughSo: bool,      // 検査用。依頼どおりになっているのに断った
  }
  // 条件を外す所。asRead に入る操作は、読んだ時の答えで決める。
  type Rule = { asRead: Set[str], unseen: bool, late: bool, refuseTwice: bool, releaseAgain: bool,
    cancelFreezes: bool }
  pure val NOW = { asRead: Set(), unseen: false, late: false, refuseTwice: false, releaseAgain: false,
    cancelFreezes: false }
  var s: State

  action init = s' = { registered: true, terms: FIRST, day: 0, clock: 0, released: Set(), firstRelease: Set(),
    cancelled: false, waiting: KINDS.mapBy(_ => Set()), releasedAfterCancel: false, releasedLate: false,
    releasedUnseen: false, refusedThoughOk: false, acceptedThoughNot: false, refusedThoughSo: false }

  def ended = s.day > 0 and s.clock >= s.day
  def asSeen(r: Request): bool = r.terms == s.terms and r.day == s.day
  // O1〜O4 の事前条件のうち、ほかの操作と時刻で変わるもの。
  def fits(k: str, r: Request, rule: Rule): bool = and {
    s.released == Set(),
    k != "日時" implies s.registered,
    rule.cancelFreezes implies not(s.cancelled),
    k == "発売" implies and { s.day > 0, not(s.cancelled), rule.late or not(ended), rule.unseen or asSeen(r) },
  }
  // もう、依頼した人の望んだ結果になっているか。発売は、見た発売内容のまま発売されていることである。
  def isSo(k: str, r: Request): bool =
    if (k == "発売") s.released.exists(x => x.terms == r.terms and x.day == r.day)
    else if (k == "修正") s.registered and s.terms == r.terms
    else if (k == "削除") not(s.registered)
    else s.day == r.day

  action read(k: str): bool = {
    val r = { terms: if (k == "修正") EDITED else s.terms, day: if (k != "日時") s.day else if (s.day == 0) 1 else 2,
      okAtRead: false }
    all { s.waiting.get(k) == Set(),
      s' = { ...s, waiting: s.waiting.set(k, Set({ ...r, okAtRead: fits(k, r, NOW) })) } }
  }
  // 依頼どおりになっているかを先に見る（A3）。確かめ直すことと残すことを、一歩で行う（P2）。
  action confirm(k: str, rule: Rule): bool = {
    nondet r = s.waiting.get(k).oneOf()
    val again = rule.releaseAgain and k == "発売" and isSo(k, r)
    val so = isSo(k, r) and not(rule.refuseTwice) and not(again)
    val ok = not(so) and (again or (if (rule.asRead.contains(k)) r.okAtRead else fits(k, r, rule)))
    val record = Set({ terms: s.terms, day: s.day, at: s.clock })
    val rest = { ...s, waiting: s.waiting.set(k, Set()),
      refusedThoughOk: s.refusedThoughOk or (fits(k, r, NOW) and not(ok) and not(so)),
      acceptedThoughNot: s.acceptedThoughNot or (ok and not(fits(k, r, NOW))),
      refusedThoughSo: s.refusedThoughSo or (isSo(k, r) and not(so) and not(ok)) }
    s' = if (not(ok)) rest
      else if (k == "発売") { ...rest, released: record,
        firstRelease: if (s.firstRelease == Set()) record else s.firstRelease,
        releasedAfterCancel: s.releasedAfterCancel or s.cancelled, releasedLate: s.releasedLate or ended,
        releasedUnseen: s.releasedUnseen or not(asSeen(r)) }
      else if (k == "修正") { ...rest, terms: r.terms }
      else if (k == "削除") { ...rest, registered: false }
      else { ...rest, day: r.day }
  }
  // O5 開催を中止する。
  action cancel = all { not(s.cancelled), s' = { ...s, cancelled: true } }
  action timePasses = all { s.clock < 2, s' = { ...s, clock: s.clock + 1 } }

  action stepWith(rule: Rule): bool = {
    nondet k = KINDS.oneOf()
    any { read(k), confirm(k, rule), cancel, timePasses, s' = s }
  }
  action step = stepWith(NOW)

  // I1 発売したチケット種別の条件と、開催の日時は、発売した時と同じで、チケット種別は消えない。
  val termsKept = s.released.forall(r => s.registered and r.terms == s.terms)
  val dayKept = s.released.forall(r => r.day == s.day)
  // I2 発売した時の条件は、主催者が決めた組のどちらかで、日時は決まっている。
  val termsWhole = s.released.forall(r => Set(FIRST, EDITED).contains(r.terms) and r.day > 0)
  // I5 中止の後に、発売は成立しない。
  val noReleaseAfterCancel = not(s.releasedAfterCancel)
  // I7 販売期間の終了時刻か、その後に、発売は成立しない。
  val releasedBeforeEnd = not(s.releasedLate)
  // I8 発売した内容は、主催者が見た発売内容である。
  val releasedAsSeen = not(s.releasedUnseen)
  // A1 条件がそろえば断らない。A2 条件が欠ければ成立させない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val refusedWhenNot = not(s.acceptedThoughNot)
  // A3 もう望んだ結果になっていれば断らず、前の記録と時刻も変えない。
  val sameAnswer = not(s.refusedThoughSo)
  val firstReleaseKept = s.released == s.firstRelease

  action done(k: str): bool = read(k).then(confirm(k, NOW))
  run changedThenReleasedTest =
    init.then(done("日時")).then(done("修正")).then(done("日時")).then(done("発売"))
      .expect(s.released == Set({ terms: EDITED, day: 2, at: 0 }))
  // 見た後に条件が直されたら断り、見直せば発売できる。
  run editMeetsReleaseTest =
    init.then(done("日時")).then(read("発売")).then(done("修正")).then(confirm("発売", NOW)).expect(s.released == Set())
      .then(done("発売")).expect(s.released == Set({ terms: EDITED, day: 1, at: 0 }))
  run allReadUnreleasedTest =
    init.then(done("日時")).then(read("発売")).then(read("修正")).then(read("削除")).then(read("日時"))
      .then(confirm("発売", NOW))
      .expect(Set("修正", "削除", "日時").forall(k => s.waiting.get(k).forall(r => r.okAtRead)))
      .then(confirm("修正", NOW)).then(confirm("削除", NOW)).then(confirm("日時", NOW))
      .expect(s.registered and s.terms == FIRST and s.day == 1)
  run cancelMeetsReleaseTest =
    init.then(done("日時")).then(read("発売")).then(cancel).expect(s.waiting.get("発売").forall(r => r.okAtRead))
      .then(confirm("発売", NOW)).expect(s.released == Set())
  run endMeetsReleaseTest =
    init.then(done("日時")).then(read("発売")).then(timePasses).expect(s.waiting.get("発売").forall(r => r.okAtRead))
      .then(confirm("発売", NOW)).expect(s.released == Set())
  // 販売期間が終わった後に、同じ発売がもう一度届いても、発売した時刻は変わらない。
  run releasedTwiceTest =
    init.then(done("日時")).then(done("発売")).then(timePasses).then(done("発売"))
      .expect(s.released == Set({ terms: FIRST, day: 1, at: 0 }) and sameAnswer)
}
