// 登録したチケット種別の発売に、同じチケット種別の修正と削除、開催の日時の変更、開催の中止、販売期間の終了時刻が重なる。
// 検証する資料：チケット種別の業務知識、チケット種別の永続化、開催の中止の業務連携。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 操作の条件の注釈は、「どんなときに断るか」の文を写したものである。式は、その文に当たらないことを表す。
// はじめの条件は1,000円で会場とエリアA。修正は、2,000円で会場だけにする。日時は、はじめは決まっていない。
// 終わった操作は何度でも依頼できるので、同じ依頼が二度届く場合も含む。
module release_overlap {
  type Terms = { price: int, areas: Set[str] }
  pure val FIRST = { price: 1000, areas: Set("会場", "エリアA") }
  pure val EDITED = { price: 2000, areas: Set("会場") }
  pure val KINDS = Set("発売", "修正", "削除", "開催の日時の変更")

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

  // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、販売期間の終了時刻ちょうどから発売を断る。
  def ended = s.day > 0 and s.clock >= s.day
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者は、自分が確認した発売内容のままチケット種別を発売する。
  def asSeen(r: Request): bool = r.terms == s.terms and r.day == s.day
  // ほかの操作と時刻で変わる条件だけを見る。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別が発売されている。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：発売したチケット種別がある
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時か、販売条件の四つの項目のどれかが決まっていない。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催が中止されている
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：販売期間の終了時刻になっている。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が見た発売内容から変わっている。
  def fits(k: str, r: Request, rule: Rule): bool = and {
    s.released == Set(),
    k != "開催の日時の変更" implies s.registered,
    rule.cancelFreezes implies not(s.cancelled),
    k == "発売" implies and { s.day > 0, not(s.cancelled), rule.late or not(ended), rule.unseen or asSeen(r) },
  }
  // もう、依頼した人の望んだ結果になっているか。
  // チケット種別の永続化「再送への応答」：主催者が見た発売内容のまま、もう発売されている。
  // チケット種別の永続化「再送への応答」：販売条件の四つの項目が、依頼した内容と同じである
  // チケット種別の永続化「再送への応答」：そのチケット種別が、もう無い
  // チケット種別の永続化「再送への応答」：開催の日時が、依頼した日時と同じである
  def isSo(k: str, r: Request): bool =
    if (k == "発売") s.released.exists(x => x.terms == r.terms and x.day == r.day)
    else if (k == "修正") s.registered and s.terms == r.terms
    else if (k == "削除") not(s.registered)
    else s.day == r.day

  action read(k: str): bool = {
    val r = { terms: if (k == "修正") EDITED else s.terms, day: if (k != "開催の日時の変更") s.day else if (s.day == 0) 1 else 2,
      okAtRead: false }
    all { s.waiting.get(k) == Set(),
      s' = { ...s, waiting: s.waiting.set(k, Set({ ...r, okAtRead: fits(k, r, NOW) })) } }
  }
  // 依頼どおりになっているかを、先に見る。読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // チケット種別の永続化「再送への応答」：依頼した人の望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // チケット種別の永続化「保存の保証」：一緒に確定すること：登録と修正では、チケット種別の一行と、入場できるエリアの全部の行。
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
  // 開催を中止する。条件は開催の中止の業務連携が定めるので、ここではいつでも起こりうることとして入れた。
  action cancel = all { not(s.cancelled), s' = { ...s, cancelled: true } }
  action timePasses = all { s.clock < 2, s' = { ...s, clock: s.clock + 1 } }

  action stepWith(rule: Rule): bool = {
    nondet k = KINDS.oneOf()
    any { read(k), confirm(k, rule), cancel, timePasses, s' = s }
  }
  action step = stepWith(NOW)

  // チケット種別の業務知識「常に成り立つ条件」：発売したチケット種別の販売条件と、その開催の日時は、発売した時のまま変わらない。
  // チケット種別の業務知識「発売後の変更と削除」：主催者は、発売したチケット種別の販売条件を変えたり、発売したチケット種別を削除したりできない。
  val termsKept = s.released.forall(r => s.registered and r.terms == s.terms)
  // チケット種別の業務知識「常に成り立つ条件」：発売したチケット種別の販売条件と、その開催の日時は、発売した時のまま変わらない。
  val dayKept = s.released.forall(r => r.day == s.day)
  // チケット種別の永続化「保存の保証」：一緒に確定すること：登録と修正では、チケット種別の一行と、入場できるエリアの全部の行。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：発売できるのは販売条件がそろった後である。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時か、販売条件の四つの項目のどれかが決まっていない。
  // 発売した時の条件が、主催者が決めた二つの組のどちらかであるかを調べる。
  val termsWhole = s.released.forall(r => Set(FIRST, EDITED).contains(r.terms) and r.day > 0)
  // 開催の中止の業務連携「許さない状態の組み合わせ」：中止された開催では、チケット種別の発売もチケットの購入も成立しない。
  val noReleaseAfterCancel = not(s.releasedAfterCancel)
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、販売期間の終了時刻ちょうどから発売を断る。
  val releasedBeforeEnd = not(s.releasedLate)
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者は、自分が確認した発売内容のままチケット種別を発売する。
  val releasedAsSeen = not(s.releasedUnseen)
  // 次の文を、二つの性質に分けて調べる。断る条件に当たらなければ断らないことと、一つでも当たれば成立させないことである。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、表の「どんなときに断るか」に一つでも当たれば主催者の操作を断り、どれにも当たらなければ断らない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val refusedWhenNot = not(s.acceptedThoughNot)
  // チケット種別の永続化「再送への応答」：依頼した人の望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  val sameAnswer = not(s.refusedThoughSo)
  // チケット種別の永続化「再送への応答」：依頼した人の望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  val firstReleaseKept = s.released == s.firstRelease

  action done(k: str): bool = read(k).then(confirm(k, NOW))
  run changedThenReleasedTest =
    init.then(done("開催の日時の変更")).then(done("修正")).then(done("開催の日時の変更")).then(done("発売"))
      .expect(s.released == Set({ terms: EDITED, day: 2, at: 0 }))
  // 見た後に条件が直されたら断り、見直せば発売できる。
  run editMeetsReleaseTest =
    init.then(done("開催の日時の変更")).then(read("発売")).then(done("修正")).then(confirm("発売", NOW)).expect(s.released == Set())
      .then(done("発売")).expect(s.released == Set({ terms: EDITED, day: 1, at: 0 }))
  run allReadUnreleasedTest =
    init.then(done("開催の日時の変更")).then(read("発売")).then(read("修正")).then(read("削除")).then(read("開催の日時の変更"))
      .then(confirm("発売", NOW))
      .expect(Set("修正", "削除", "開催の日時の変更").forall(k => s.waiting.get(k).forall(r => r.okAtRead)))
      .then(confirm("修正", NOW)).then(confirm("削除", NOW)).then(confirm("開催の日時の変更", NOW))
      .expect(s.registered and s.terms == FIRST and s.day == 1)
  run cancelMeetsReleaseTest =
    init.then(done("開催の日時の変更")).then(read("発売")).then(cancel).expect(s.waiting.get("発売").forall(r => r.okAtRead))
      .then(confirm("発売", NOW)).expect(s.released == Set())
  run endMeetsReleaseTest =
    init.then(done("開催の日時の変更")).then(read("発売")).then(timePasses).expect(s.waiting.get("発売").forall(r => r.okAtRead))
      .then(confirm("発売", NOW)).expect(s.released == Set())
  // 販売期間が終わった後に、同じ発売がもう一度届いても、発売した時刻は変わらない。
  run releasedTwiceTest =
    init.then(done("開催の日時の変更")).then(done("発売")).then(timePasses).then(done("発売"))
      .expect(s.released == Set({ terms: FIRST, day: 1, at: 0 }) and sameAnswer)
}
