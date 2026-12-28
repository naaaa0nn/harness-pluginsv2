// 一つの開催で、エリアを足す、退場を記録するかを変える、チケット種別を発売する操作が、二件まで重なる。
// 検証する資料：入場の抽象モデル。注記の I、A、O、P は、その資料の記号である。
// チケット種別Aは会場だけに、チケット種別Bは会場とエリアAに入場できる。エリアは、はじめは一つも無い。
// 終わった操作は何度でも依頼できるので、同じ依頼が二度届く場合も含む。
module area_overlap {
  pure val SLOTS = Set(1, 2)
  pure val KINDS = Set("種類A", "種類B")
  pure def areasOf(k: str): Set[str] = if (k == "種類A") Set("会場") else Set("会場", "エリアA")
  // 足せるエリア。「会場2」は二つめの会場、「奥」はエリアAの中に作るエリアである。
  pure val PLACES = Set("会場", "会場2", "エリアA", "奥")
  pure val VENUES = Set("会場", "会場2")

  // kind は「足す」「設定」「発売」。target は、エリアかチケット種別。byOrganizer は、依頼したのが主催者か。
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
  // off の「見た内容」は発売で見た発売内容を比べない。「二度目を断る」「見分けない」は、もう一度届いた依頼の扱いを変える。
  type Rule = { asRead: Set[str], off: Set[str] }
  pure val NOW = { asRead: Set(), off: Set() }
  var s: State

  action init = s' = { areas: Set(), recordsLeaving: PLACES.mapBy(_ => true), released: KINDS.mapBy(_ => Set()),
    areasAtRelease: Set(), waiting: SLOTS.mapBy(_ => Set()), byOther: false,
    refusedThoughOk: false, acceptedThoughNot: false, refusedThoughSo: false, addedTwice: false, releasedUnseen: false }

  def isReleased(k: str): bool = s.released.get(k) != Set()
  def anyReleased = KINDS.exists(k => isReleased(k))
  // O1 エリアを足す。
  def canAdd(a: str, off: Set[str]): bool = and {
    not(s.areas.contains(a)),
    off.contains("発売") or not(anyReleased),
    if (VENUES.contains(a)) off.contains("会場は一つ") or s.areas.intersect(VENUES) == Set()
    else if (a == "奥") off.contains("中の中") and s.areas.contains("エリアA")
    else s.areas.contains("会場"),
  }
  // O2 退場を記録するかを変える。そのエリアに入場できるチケット種別だけを見る。
  def canSet(a: str, off: Set[str]): bool = and {
    s.areas.contains(a),
    if (off.contains("どの種類でも")) not(anyReleased)
    else off.contains("発売") or KINDS.forall(k => isReleased(k) implies not(areasOf(k).contains(a))),
  }
  // O5 チケット種別を発売する。ここでは、入場できるエリアが用意されていることと、見たエリアと退場を記録するかの設定のままであることを見る。
  def seenNow(k: str): Seen = { areas: s.areas, leaving: areasOf(k).intersect(s.areas).filter(a => s.recordsLeaving.get(a)) }
  def canRelease(r: Request, off: Set[str]): bool = and {
    not(isReleased(r.target)), areasOf(r.target).subseteq(s.areas), off.contains("見た内容") or r.seen == seenNow(r.target),
  }
  def fits(r: Request, off: Set[str]): bool = and {
    r.byOrganizer or off.contains("主催者"),
    if (r.kind == "足す") canAdd(r.target, off) else if (r.kind == "設定") canSet(r.target, off) else canRelease(r, off),
  }

  // もう、依頼した人の望んだ結果になっているか。足すエリアは、依頼ごとに決まる area_id で見分ける。
  def isSo(r: Request): bool = r.byOrganizer and
    (if (r.kind == "足す") s.areas.contains(r.target)
    else if (r.kind == "設定") s.areas.contains(r.target) and s.recordsLeaving.get(r.target) == r.setTo
    else isReleased(r.target) and r.seen == seenNow(r.target))

  action read(i: int, kind: str, target: str, byOrganizer: bool): bool = {
    val r = { kind: kind, target: target, byOrganizer: byOrganizer, okAtRead: false,
      setTo: kind == "設定" and not(s.recordsLeaving.get(target)),
      seen: if (kind == "発売") seenNow(target) else { areas: Set(), leaving: Set() } }
    all { s.waiting.get(i) == Set(),
      s' = { ...s, waiting: s.waiting.set(i, Set({ ...r, okAtRead: fits(r, Set()) })) } }
  }
  // 確かめ直すことと残すことを、一歩で行う（P1）。
  action confirm(i: int, rule: Rule): bool = {
    nondet r = s.waiting.get(i).oneOf()
    val twin = rule.off.contains("見分けない") and r.kind == "足す" and isSo(r) and not(VENUES.contains(r.target)) and not(anyReleased)
    val so = isSo(r) and not(rule.off.contains("二度目を断る")) and not(twin)
    val ok = not(so) and (twin or (if (rule.asRead.contains(r.kind)) r.okAtRead else fits(r, rule.off)))
    val rest = { ...s, waiting: s.waiting.set(i, Set()), byOther: s.byOther or (ok and not(r.byOrganizer)),
      refusedThoughOk: s.refusedThoughOk or (not(ok) and not(so) and fits(r, Set())),
      refusedThoughSo: s.refusedThoughSo or (isSo(r) and not(so) and not(ok)), addedTwice: s.addedTwice or twin,
      releasedUnseen: s.releasedUnseen or (ok and r.kind == "発売" and r.seen != seenNow(r.target)),
      acceptedThoughNot: s.acceptedThoughNot or (ok and not(fits(r, Set()))) }
    s' = if (not(ok)) rest
      else if (r.kind == "足す") { ...rest, areas: s.areas.union(Set(r.target)) }
      else if (r.kind == "設定") { ...rest, recordsLeaving: s.recordsLeaving.set(r.target, r.setTo) }
      else { ...rest, released: s.released.set(r.target, Set(s.recordsLeaving)),
        areasAtRelease: if (anyReleased) s.areasAtRelease else Set(s.areas) }
  }

  action stepWith(rule: Rule): bool = {
    nondet i = SLOTS.oneOf()
    nondet a = PLACES.oneOf()
    nondet k = KINDS.oneOf()
    nondet mine = Set(true, false).oneOf()
    any { read(i, "足す", a, mine), read(i, "設定", a, mine), read(i, "発売", k, mine), confirm(i, rule), s' = s }
  }
  action step = stepWith(NOW)

  // I6 チケット種別を一つでも発売した後は、その開催のエリアが、発売した時と同じである。
  val areasKept = s.areasAtRelease.forall(areas => areas == s.areas)
  // I7 発売したチケット種別で入場できるエリアの、退場を記録するかは、発売した時と同じである。
  val settingKept = KINDS.forall(k => s.released.get(k).forall(at =>
    areasOf(k).forall(a => at.get(a) == s.recordsLeaving.get(a))))
  // I8 会場は多くても一つで、会場内のエリアがあれば、会場がある。会場内のエリアの中に、エリアは無い。
  val oneVenue = and { s.areas.intersect(VENUES).size() <= 1, not(s.areas.contains("奥")),
    s.areas.contains("エリアA") implies s.areas.contains("会場") }
  // I9 エリアと退場を記録するかの設定を変えたのは、主催者である。
  val onlyByOrganizer = not(s.byOther)
  // A1 条件がそろえば断らない。A2 条件が欠ければ成立させない。
  val acceptedWhenOk = not(s.refusedThoughOk)
  val refusedWhenNot = not(s.acceptedThoughNot)
  // A4 もう望んだ結果になっていれば、断らない。I10 一つの依頼から増えるエリアは、多くても一つである。
  val sameAnswer = not(s.refusedThoughSo)
  val addedOnce = not(s.addedTwice)
  // O5 発売は、主催者が見たエリアと退場を記録するかの設定のままのときだけ成立する。
  val releasedAsSeen = not(s.releasedUnseen)

  action done(kind: str, target: str): bool = read(1, kind, target, true).then(confirm(1, NOW))
  run preparedThenReleasedTest =
    init.then(done("足す", "会場")).then(done("足す", "エリアA")).then(done("設定", "エリアA")).then(done("発売", "種類B"))
      .expect(s.released.get("種類B").forall(at => at.get("会場") and not(at.get("エリアA"))))
  // チケット種別Aを発売した後でも、チケット種別Aでは入場できないエリアAの退場を記録するかの設定は変えられる。
  run otherAreaStillChangesTest =
    init.then(done("足す", "会場")).then(done("足す", "エリアA")).then(done("発売", "種類A")).then(done("設定", "エリアA"))
      .expect(not(s.recordsLeaving.get("エリアA")) and settingKept)
  run addMeetsReleaseTest =
    init.then(done("足す", "会場")).then(read(2, "足す", "エリアA", true)).expect(s.waiting.get(2).forall(r => r.okAtRead))
      .then(done("発売", "種類A")).then(confirm(2, NOW)).expect(s.areas == Set("会場"))
  // 発売を依頼した後にエリアが増えたら断り、見直せば発売できる。
  run releaseMeetsAddTest =
    init.then(done("足す", "会場")).then(read(2, "発売", "種類A", true)).then(done("足す", "エリアA"))
      .then(confirm(2, NOW)).expect(s.areasAtRelease == Set())
      .then(done("発売", "種類A")).expect(s.areasAtRelease == Set(Set("会場", "エリアA")))
  // 会場内のエリアを足す依頼がもう一度、発売の後に届いても、断らず、エリアは増えない。
  run addedAgainTest =
    init.then(done("足す", "会場")).then(done("足す", "エリアA")).then(done("発売", "種類A")).then(done("足す", "エリアA"))
      .expect(s.areas == Set("会場", "エリアA") and sameAnswer)
  run settingMeetsReleaseTest =
    init.then(done("足す", "会場")).then(read(2, "設定", "会場", true)).expect(s.waiting.get(2).forall(r => r.okAtRead))
      .then(done("発売", "種類A")).then(confirm(2, NOW)).expect(s.recordsLeaving.get("会場"))
  run twoVenuesMeetTest =
    init.then(read(1, "足す", "会場", true)).then(read(2, "足す", "会場2", true))
      .expect(SLOTS.forall(i => s.waiting.get(i).forall(r => r.okAtRead)))
      .then(confirm(1, NOW)).then(confirm(2, NOW)).expect(s.areas == Set("会場"))
}
