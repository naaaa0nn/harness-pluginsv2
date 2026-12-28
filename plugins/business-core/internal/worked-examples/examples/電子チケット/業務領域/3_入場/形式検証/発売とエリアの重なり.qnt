// 一つの開催で、エリアを足す、退場を記録するかを変える、チケット種別を発売する操作が、二件まで重なる。
// 検証する資料：入場の業務知識、入場の永続化、チケット種別の業務知識、チケット種別の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// チケット種別Aは会場だけに、チケット種別Bは会場とエリアAに入場できる。エリアは、はじめは一つも無い。
// 終わった操作は何度でも依頼できるので、同じ依頼が二度届く場合も含む。
module area_overlap {
  pure val SLOTS = Set(1, 2)
  pure val KINDS = Set("チケット種別A", "チケット種別B")
  pure def areasOf(k: str): Set[str] = if (k == "チケット種別A") Set("会場") else Set("会場", "エリアA")
  // 足せるエリア。「二つめの会場」と「エリアAの中のエリア」は、足すことを断るかを調べるために入れた。
  pure val PLACES = Set("会場", "二つめの会場", "エリアA", "エリアAの中のエリア")
  pure val VENUES = Set("会場", "二つめの会場")

  // kind は「エリアを足す」「退場を記録するかの設定の変更」「発売」。target は、エリアかチケット種別。byOrganizer は、依頼したのが主催者か。
  // setTo は、退場を記録するかの設定の変更で依頼した値。seen は、発売で主催者が見た、エリアの一覧と、チケット種別で入場できるエリアの設定。
  type Seen = { areas: Set[str], leaving: Set[str] }
  type Request = { kind: str, target: str, byOrganizer: bool, setTo: bool, seen: Seen, okAtRead: bool }
  type State = {
    areas: Set[str],                       // 用意したエリア
    recordsLeaving: str -> bool,           // エリアごとに、退場を記録するか
    released: str -> Set[str -> bool],     // チケット種別ごとの、発売した時の退場を記録するかの設定。発売する前は空
    areasAtRelease: Set[Set[str]],         // 最初のチケット種別を発売した時のエリア
    waiting: int -> Set[Request],          // 確定を待つ操作
    byOther: bool,                         // 検査用。主催者でない人の操作が成立した
    refusedThoughOk: bool,                 // 検査用。条件がそろっているのに断った
    acceptedThoughNot: bool,               // 検査用。条件が欠けているのに成立した
    refusedThoughSo: bool,                 // 検査用。依頼どおりになっているのに断った
    addedTwice: bool,                      // 検査用。二度届いた一つの依頼から、エリアが二つできた
    releasedUnseen: bool,                  // 検査用。主催者が見ていないエリアか退場を記録するかの設定で、発売が成立した
  }
  // 条件を外す所。asRead に入る種類の操作は、読んだ時の答えで決める。off に入る条件は、確かめない。
  // off の「見た発売内容」は発売で見た発売内容を比べない。「二度目を断る」「見分けない」は、もう一度届いた依頼の扱いを変える。
  type Rule = { asRead: Set[str], off: Set[str] }
  pure val NOW = { asRead: Set(), off: Set() }
  var s: State

  action init = s' = { areas: Set(), recordsLeaving: PLACES.mapBy(_ => true), released: KINDS.mapBy(_ => Set()),
    areasAtRelease: Set(), waiting: SLOTS.mapBy(_ => Set()), byOther: false,
    refusedThoughOk: false, acceptedThoughNot: false, refusedThoughSo: false, addedTwice: false, releasedUnseen: false }

  def isReleased(k: str): bool = s.released.get(k) != Set()
  def anyReleased = KINDS.exists(k => isReleased(k))
  // エリアを足す。注釈は断るときの文で、式は、その文に当たらないことを表す。
  // 入場の業務知識「エリアと退場を記録するかの設定」：その開催のチケット種別を一つでも発売した後に、エリアを足そうとしている
  // 入場の業務知識「エリアと退場を記録するかの設定」：すでに会場があるのに、会場をもう一つ足そうとしている
  // 入場の業務知識「エリアと退場を記録するかの設定」：会場内のエリアの中に、エリアを作ろうとしている
  // 入場の業務知識「エリアと退場を記録するかの設定」：まだ会場が無いのに、会場内のエリアを足そうとしている
  def canAdd(a: str, off: Set[str]): bool = and {
    not(s.areas.contains(a)),
    off.contains("発売") or not(anyReleased),
    if (VENUES.contains(a)) off.contains("会場は一つ") or s.areas.intersect(VENUES) == Set()
    else if (a == "エリアAの中のエリア") off.contains("会場内のエリアの中") and s.areas.contains("エリアA")
    else s.areas.contains("会場"),
  }
  // 退場を記録するかの設定を変える。注釈は断るときの文で、式は、その文に当たらないことを表す。
  // 入場の業務知識「エリアと退場を記録するかの設定」：そのエリアに入場できるチケット種別を一つでも発売した後に、退場を記録するかの設定を変えようとしている
  // 入場の永続化「保存の保証」：発売したチケット種別では入場できないエリアの、退場を記録するかの設定を変えること。
  def canSet(a: str, off: Set[str]): bool = and {
    s.areas.contains(a),
    if (off.contains("どのチケット種別でも")) not(anyReleased)
    else off.contains("発売") or KINDS.forall(k => isReleased(k) implies not(areasOf(k).contains(a))),
  }
  // チケット種別を発売する。ここでは、入場できるエリアが用意されていることと、主催者が見たエリアと退場を記録するかの設定のままであることを見る。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催に用意したエリアと、入場できるエリアの退場を記録するかの設定も含む。
  def seenNow(k: str): Seen = { areas: s.areas, leaving: areasOf(k).intersect(s.areas).filter(a => s.recordsLeaving.get(a)) }
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別がもう発売されている。
  // チケット種別の業務知識「設定項目」：会場と、同じ開催の会場内のエリアから選んだもの
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者は、自分が確認した発売内容のままチケット種別を発売する。
  def canRelease(r: Request, off: Set[str]): bool = and {
    not(isReleased(r.target)), areasOf(r.target).subseteq(s.areas), off.contains("見た発売内容") or r.seen == seenNow(r.target),
  }
  // 入場の永続化「保存の保証」：操作する人が、その開催の主催者であること。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時とチケット種別を決めるのは、その開催の主催者である。
  def fits(r: Request, off: Set[str]): bool = and {
    r.byOrganizer or off.contains("主催者"),
    if (r.kind == "エリアを足す") canAdd(r.target, off) else if (r.kind == "退場を記録するかの設定の変更") canSet(r.target, off) else canRelease(r, off),
  }

  // もう、依頼した人の望んだ結果になっているか。
  // 入場の永続化「エリアの用意の再送への応答」：足し始めた時に決めたarea_idのエリアが、その開催にもうある
  // 入場の永続化「エリアの用意の再送への応答」：そのエリアの退場を記録するかの設定が、依頼したとおりになっている
  // チケット種別の永続化「再送への応答」：主催者が見た発売内容のまま、もう発売されている。
  def isSo(r: Request): bool = r.byOrganizer and
    (if (r.kind == "エリアを足す") s.areas.contains(r.target)
    else if (r.kind == "退場を記録するかの設定の変更") s.areas.contains(r.target) and s.recordsLeaving.get(r.target) == r.setTo
    else isReleased(r.target) and r.seen == seenNow(r.target))

  action read(i: int, kind: str, target: str, byOrganizer: bool): bool = {
    val r = { kind: kind, target: target, byOrganizer: byOrganizer, okAtRead: false,
      setTo: kind == "退場を記録するかの設定の変更" and not(s.recordsLeaving.get(target)),
      seen: if (kind == "発売") seenNow(target) else { areas: Set(), leaving: Set() } }
    all { s.waiting.get(i) == Set(),
      s' = { ...s, waiting: s.waiting.set(i, Set({ ...r, okAtRead: fits(r, Set()) })) } }
  }
  // 読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  action confirm(i: int, rule: Rule): bool = {
    nondet r = s.waiting.get(i).oneOf()
    val twin = rule.off.contains("見分けない") and r.kind == "エリアを足す" and isSo(r) and not(VENUES.contains(r.target)) and not(anyReleased)
    val so = isSo(r) and not(rule.off.contains("二度目を断る")) and not(twin)
    val ok = not(so) and (twin or (if (rule.asRead.contains(r.kind)) r.okAtRead else fits(r, rule.off)))
    val rest = { ...s, waiting: s.waiting.set(i, Set()), byOther: s.byOther or (ok and not(r.byOrganizer)),
      refusedThoughOk: s.refusedThoughOk or (not(ok) and not(so) and fits(r, Set())),
      refusedThoughSo: s.refusedThoughSo or (isSo(r) and not(so) and not(ok)), addedTwice: s.addedTwice or twin,
      releasedUnseen: s.releasedUnseen or (ok and r.kind == "発売" and r.seen != seenNow(r.target)),
      acceptedThoughNot: s.acceptedThoughNot or (ok and not(fits(r, Set()))) }
    s' = if (not(ok)) rest
      else if (r.kind == "エリアを足す") { ...rest, areas: s.areas.union(Set(r.target)) }
      else if (r.kind == "退場を記録するかの設定の変更") { ...rest, recordsLeaving: s.recordsLeaving.set(r.target, r.setTo) }
      else { ...rest, released: s.released.set(r.target, Set(s.recordsLeaving)),
        areasAtRelease: if (anyReleased) s.areasAtRelease else Set(s.areas) }
  }

  action stepWith(rule: Rule): bool = {
    nondet i = SLOTS.oneOf()
    nondet a = PLACES.oneOf()
    nondet k = KINDS.oneOf()
    nondet mine = Set(true, false).oneOf()
    any { read(i, "エリアを足す", a, mine), read(i, "退場を記録するかの設定の変更", a, mine), read(i, "発売", k, mine), confirm(i, rule), s' = s }
  }
  action step = stepWith(NOW)

  // 入場の業務知識「常に成り立つ条件」：一枚のチケットで入場できるエリアと、来場者が同じエリアに戻れるかを決める設定は、発売した時のまま変わらない。会場内のエリアも増えない。
  val areasKept = s.areasAtRelease.forall(areas => areas == s.areas)
  // 入場の業務知識「常に成り立つ条件」：一枚のチケットで入場できるエリアと、来場者が同じエリアに戻れるかを決める設定は、発売した時のまま変わらない。会場内のエリアも増えない。
  val settingKept = KINDS.forall(k => s.released.get(k).forall(at =>
    areasOf(k).forall(a => at.get(a) == s.recordsLeaving.get(a))))
  // 入場の業務知識「エリア」：一つの開催に、会場は一つだけである。
  // 入場の業務知識「エリア」：主催者は、会場内のエリアの中に、さらにエリアを作ることはできない。
  // 入場の業務知識「エリアと退場を記録するかの設定」：まだ会場が無いのに、会場内のエリアを足そうとしている
  val oneVenue = and { s.areas.intersect(VENUES).size() <= 1, not(s.areas.contains("エリアAの中のエリア")),
    s.areas.contains("エリアA") implies s.areas.contains("会場") }
  // 入場の永続化「保存の保証」：操作する人が、その開催の主催者であること。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時とチケット種別を決めるのは、その開催の主催者である。
  val onlyByOrganizer = not(s.byOther)
  // 次の文を、二つの性質に分けて調べる。断る条件に当たらなければ断らないことと、一つでも当たれば成立させないことである。
  // 入場の業務知識「エリアと退場を記録するかの設定」：表のどれかに当たれば、プロダクトは主催者の操作を断り、エリアも退場を記録するかの設定も変えない。どれにも当たらなければ、断らない。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、表の「どんなときに断るか」に一つでも当たれば主催者の操作を断り、どれにも当たらなければ断らない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val refusedWhenNot = not(s.acceptedThoughNot)
  // 入場の永続化「エリアの用意の再送への応答」：依頼どおりになっていることは断らないという決まりを、エリアの用意にも当てはめる。
  // チケット種別の永続化「再送への応答」：依頼した人の望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  val sameAnswer = not(s.refusedThoughSo)
  // 入場の永続化「エリアの用意の再送への応答」：足すエリアのarea_idは、主催者が足し始めた時に決め、送り直すときも同じ値を使う。
  val addedOnce = not(s.addedTwice)
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者は、自分が確認した発売内容のままチケット種別を発売する。
  val releasedAsSeen = not(s.releasedUnseen)

  action done(kind: str, target: str): bool = read(1, kind, target, true).then(confirm(1, NOW))
  run preparedThenReleasedTest =
    init.then(done("エリアを足す", "会場")).then(done("エリアを足す", "エリアA")).then(done("退場を記録するかの設定の変更", "エリアA")).then(done("発売", "チケット種別B"))
      .expect(s.released.get("チケット種別B").forall(at => at.get("会場") and not(at.get("エリアA"))))
  // チケット種別Aを発売した後でも、チケット種別Aでは入場できないエリアAの退場を記録するかの設定は変えられる。
  run otherAreaStillChangesTest =
    init.then(done("エリアを足す", "会場")).then(done("エリアを足す", "エリアA")).then(done("発売", "チケット種別A")).then(done("退場を記録するかの設定の変更", "エリアA"))
      .expect(not(s.recordsLeaving.get("エリアA")) and settingKept)
  run addMeetsReleaseTest =
    init.then(done("エリアを足す", "会場")).then(read(2, "エリアを足す", "エリアA", true)).expect(s.waiting.get(2).forall(r => r.okAtRead))
      .then(done("発売", "チケット種別A")).then(confirm(2, NOW)).expect(s.areas == Set("会場"))
  // 発売を依頼した後にエリアが増えたら断り、見直せば発売できる。
  run releaseMeetsAddTest =
    init.then(done("エリアを足す", "会場")).then(read(2, "発売", "チケット種別A", true)).then(done("エリアを足す", "エリアA"))
      .then(confirm(2, NOW)).expect(s.areasAtRelease == Set())
      .then(done("発売", "チケット種別A")).expect(s.areasAtRelease == Set(Set("会場", "エリアA")))
  // 会場内のエリアを足す依頼がもう一度、発売の後に届いても、断らず、エリアは増えない。
  run addedAgainTest =
    init.then(done("エリアを足す", "会場")).then(done("エリアを足す", "エリアA")).then(done("発売", "チケット種別A")).then(done("エリアを足す", "エリアA"))
      .expect(s.areas == Set("会場", "エリアA") and sameAnswer)
  run settingMeetsReleaseTest =
    init.then(done("エリアを足す", "会場")).then(read(2, "退場を記録するかの設定の変更", "会場", true)).expect(s.waiting.get(2).forall(r => r.okAtRead))
      .then(done("発売", "チケット種別A")).then(confirm(2, NOW)).expect(s.recordsLeaving.get("会場"))
  run twoVenuesMeetTest =
    init.then(read(1, "エリアを足す", "会場", true)).then(read(2, "エリアを足す", "二つめの会場", true))
      .expect(SLOTS.forall(i => s.waiting.get(i).forall(r => r.okAtRead)))
      .then(confirm(1, NOW)).then(confirm(2, NOW)).expect(s.areas == Set("会場"))
}
