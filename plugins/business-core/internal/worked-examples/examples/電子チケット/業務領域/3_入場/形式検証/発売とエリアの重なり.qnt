// 一つの開催で、エリアを足す、退場を記録するかを変える、チケット種別を発売する操作が、二件まで重なる。
// 検証する資料：入場の業務知識、入場の永続化、チケット種別の業務知識、チケット種別の永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// チケット種別Aは会場だけに、チケット種別Bは会場とエリアAに入場できる。エリアは、はじめは一つも無い。
// 終わった操作は何度でも依頼できるので、同じ依頼が二度届く場合も、間に別の値へ変わった後に前の依頼が届く場合も含む。
module area_overlap {
  pure val SLOTS = Set(1, 2)
  pure val KINDS = Set("チケット種別A", "チケット種別B")
  // 足せるエリア。会場が二つあるのは、どちらを先に足しても、二つめを断るかを調べるためである。
  // 「エリアAの中のエリア」は、足すことを断るかを調べるために入れた。
  pure val VENUES = Set("会場X", "会場Y")
  pure val PLACES = VENUES.union(Set("エリアA", "エリアAの中のエリア"))
  // 送り直した依頼を見分けないと、エリアAとは別に足されるエリア。今の決まりでは、足されない。
  pure val COPY = "もう一つのエリアA"
  // チケット種別で入場できるエリアか。会場は、どちらでも、足したほうの会場である。
  pure def enters(k: str, a: str): bool = VENUES.contains(a) or (k == "チケット種別B" and a == "エリアA")

  // kind は「エリアを足す」「退場を記録するかの設定の変更」「発売」。target は、エリアかチケット種別。byOrganizer は、依頼したのが主催者か。
  // setTo は、退場を記録するかの設定の変更で依頼した値。seen は、発売で主催者が見た、エリアの一覧と、入場できるエリアのうち退場を記録するもの。
  type Seen = { areas: Set[str], leaving: Set[str] }
  type Request = { kind: str, target: str, byOrganizer: bool, setTo: bool, seen: Seen, okAtRead: bool }
  type State = {
    areas: Set[str],                       // 用意したエリア
    leaving: Set[str],                     // 用意したエリアのうち、退場を記録するもの
    released: str -> Set[Seen],            // チケット種別ごとの、発売した時のエリアの一覧と、退場を記録するエリア。発売する前は空
    waiting: int -> Set[Request],          // 確定を待つ操作
    answer: str,                           // 直前の確定への答え。「成立した」「依頼どおりになっている」「断った」。ほかの操作の後は空
    last: Set[(str, str, bool, Seen)],  // 検査用。最後に成立した依頼。その後に記録は変わっていない
    faults: Set[str],                      // 検査用。直前の確定の前と後を比べて見つけた、決まりと違う結果
  }
  // 条件を外す所。asRead に入る種類の操作は、読んだ時の答えで決める。off に入る条件は、確かめない。
  // off の「二度目を断る」「見分けない」は、もう一度届いた依頼の扱いを変える。
  // misread に入る操作は、再送への応答の表を、操作でも性質でも読み違える。
  type Rule = { asRead: Set[str], off: Set[str], misread: Set[str] }
  pure val NOW = { asRead: Set(), off: Set(), misread: Set() }
  var s: State

  action init = s' = { areas: Set(), leaving: Set(), released: KINDS.mapBy(_ => Set()), waiting: SLOTS.mapBy(_ => Set()),
    answer: "", last: Set(), faults: Set() }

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
    else off.contains("会場が先") or s.areas.intersect(VENUES) != Set(),
  }
  // 退場を記録するかの設定を変える。注釈は断るときの文で、式は、その文に当たらないことを表す。
  // 入場の業務知識「エリアと退場を記録するかの設定」：そのエリアに入場できるチケット種別を一つでも発売した後に、退場を記録するかの設定を変えようとしている
  // 入場の永続化「保存の保証」：発売したチケット種別では入場できないエリアの、退場を記録するかの設定を変えること。
  def canSet(a: str, off: Set[str]): bool = and {
    s.areas.contains(a),
    if (off.contains("どのチケット種別でも")) not(anyReleased)
    else off.contains("発売") or KINDS.forall(k => isReleased(k) implies not(enters(k, a))),
  }
  // チケット種別を発売する。ここでは、入場できるエリアが用意されていることと、主催者が見たエリアと退場を記録するかの設定のままであることを見る。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催に用意したエリアと、入場できるエリアの退場を記録するかの設定も含む。
  def seenNow(k: str): Seen = { areas: s.areas, leaving: s.leaving.filter(a => enters(k, a)) }
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別がもう発売されている。
  // チケット種別の業務知識「設定項目」：会場と、同じ開催の会場内のエリアから選んだもの
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者は、自分が確認した発売内容のままチケット種別を発売する。
  def canRelease(r: Request, off: Set[str]): bool = and {
    not(isReleased(r.target)), s.areas.intersect(VENUES) != Set(), r.target == "チケット種別B" implies s.areas.contains("エリアA"),
    off.contains("見たエリア") or r.seen.areas == s.areas,
    off.contains("見た退場の設定") or r.seen.leaving == seenNow(r.target).leaving,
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
    else if (r.kind == "退場を記録するかの設定の変更") s.areas.contains(r.target) and s.leaving.contains(r.target) == r.setTo
    else s.released.get(r.target).contains(r.seen))

  action read(i: int, kind: str, target: str, byOrganizer: bool, setTo: bool): bool = {
    val r = { kind: kind, target: target, byOrganizer: byOrganizer, okAtRead: false, setTo: setTo,
      seen: if (kind == "発売") seenNow(target) else { areas: Set(), leaving: Set() } }
    all { s.waiting.get(i) == Set(),
      s' = { ...s, answer: "", faults: Set(), waiting: s.waiting.set(i, Set({ ...r, okAtRead: fits(r, Set()) })) } }
  }
  // 読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  action confirm(i: int, rule: Rule): bool = {
    nondet r = s.waiting.get(i).oneOf()
    val done = isSo(r) and not(rule.misread.contains(r.kind))
    val twin = and { rule.off.contains("見分けない"), r.kind == "エリアを足す", r.target == "エリアA", isSo(r), not(anyReleased) }
    val so = done and not(rule.off.contains("二度目を断る")) and not(twin)
    val ok = not(so) and (twin or (if (rule.asRead.contains(r.kind)) r.okAtRead else fits(r, rule.off)))
    val rest = { ...s, waiting: s.waiting.set(i, Set()), faults: Set() }
    val after = if (not(ok)) rest
      // 足した直後のエリアは、退場を記録する。
      else if (r.kind == "エリアを足す") { val a = if (twin) COPY else r.target
        { ...rest, areas: s.areas.union(Set(a)), leaving: s.leaving.union(Set(a)) } }
      else if (r.kind == "退場を記録するかの設定の変更") { ...rest, leaving: if (r.setTo) s.leaving.union(Set(r.target)) else s.leaving.exclude(Set(r.target)) }
      else { ...rest, released: s.released.set(r.target, Set(seenNow(r.target))) }
    val answer = if (so) "依頼どおりになっている" else if (ok) "成立した" else "断った"
    s' = { ...after, answer: answer, last: if (ok) Set((r.kind, r.target, r.setTo, r.seen)) else s.last,
      faults: faultsOf(s, r, answer, after, rule.misread) }
  }

  action stepWith(rule: Rule): bool = {
    nondet i = SLOTS.oneOf()
    nondet a = PLACES.oneOf()
    nondet k = KINDS.oneOf()
    nondet mine = Set(true, false).oneOf()
    nondet setTo = Set(true, false).oneOf()
    any { read(i, "エリアを足す", a, mine, false), read(i, "退場を記録するかの設定の変更", a, mine, setTo), read(i, "発売", k, mine, false),
      confirm(i, rule), s' = s }
  }
  action step = stepWith(NOW)

  // ---- 性質 ----
  // 上の操作の条件を使わず、決まりの文から別に書く。同じ式で正誤を決めると、式が文と違っていても見つからないからである。
  pure def hasVenue(b: State): bool = b.areas.contains("会場X") or b.areas.contains("会場Y")
  // 確定する直前の状態 b に、依頼を断る理由があるか。
  pure def mustRefuse(b: State, r: Request): bool = {
    val onSale = KINDS.filter(k => b.released.get(k).size() > 0)
    or {
      // 入場の永続化「保存の保証」：操作する人が、その開催の主催者であること。
      // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時とチケット種別を決めるのは、その開催の主催者である。
      not(r.byOrganizer),
      // 入場の業務知識「エリアと退場を記録するかの設定」：片方の会場にだけ入場できるチケットを示した来場者が、もう一方の会場の入口で断られる
      r.kind == "エリアを足す" and Set("会場X", "会場Y").contains(r.target) and hasVenue(b),
      // 入場の業務知識「エリアと退場を記録するかの設定」：来場者がそのエリアへ行くまでに通る、会場の入口が無い
      r.kind == "エリアを足す" and r.target == "エリアA" and not(hasVenue(b)),
      // 入場の業務知識「エリア」：主催者は、会場内のエリアの中に、さらにエリアを作ることはできない。
      r.kind == "エリアを足す" and r.target == "エリアAの中のエリア",
      // 入場の業務知識「エリアと退場を記録するかの設定」：会場の中で行けると思っていた場所が、購入した後に、別のチケットの要る場所になってしまう
      r.kind == "エリアを足す" and onSale != Set(),
      // 入場の業務知識「エリアと退場を記録するかの設定」：戻れると思って購入した人のチケットで、来場者が戻れなくなる
      // エリアAに入場できるのは、チケット種別Bだけである。会場には、どちらでも入場できる。
      r.kind == "退場を記録するかの設定の変更" and onSale.contains("チケット種別B"),
      r.kind == "退場を記録するかの設定の変更" and onSale.contains("チケット種別A") and r.target != "エリアA",
      r.kind == "退場を記録するかの設定の変更" and not(b.areas.contains(r.target)),
      // チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別がもう発売されている。
      r.kind == "発売" and onSale.contains(r.target),
      // チケット種別の業務知識「登録・変更・削除・発売の条件」：入場できるエリアに会場が含まれていない。
      r.kind == "発売" and not(hasVenue(b)),
      r.kind == "発売" and r.target == "チケット種別B" and not(b.areas.contains("エリアA")),
      // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が確認した発売内容からいずれかの項目が変わっていれば、プロダクトは発売を断る。
      r.kind == "発売" and r.seen.areas != b.areas,
      r.kind == "発売" and b.areas.exists(a => (r.target == "チケット種別B" or a != "エリアA") and r.seen.leaving.contains(a) != b.leaving.contains(a)),
    }
  }
  // 依頼した人の望んだ結果が、確定する直前の状態 b で、もう成り立っているか。
  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  pure def alreadySo(b: State, r: Request): bool = r.byOrganizer and or {
    r.kind == "エリアを足す" and b.areas.exists(a => a == r.target),
    r.kind == "退場を記録するかの設定の変更" and r.setTo and b.leaving.contains(r.target),
    r.kind == "退場を記録するかの設定の変更" and not(r.setTo) and b.areas.exclude(b.leaving).contains(r.target),
    r.kind == "発売" and b.released.get(r.target).exists(at => at.areas == r.seen.areas and at.leaving == r.seen.leaving),
  }
  // 依頼どおりの結果だけが、確定した後の状態 after に残ったか。
  pure def onlyAsked(b: State, r: Request, after: State): bool =
    if (r.kind == "エリアを足す") and { after.areas == b.areas.union(Set(r.target)), after.areas != b.areas,
      after.leaving.intersect(b.areas) == b.leaving, after.released == b.released }
    else if (r.kind == "退場を記録するかの設定の変更") and { after.leaving.contains(r.target) == r.setTo, after.areas == b.areas, after.released == b.released,
      b.areas.forall(a => a == r.target or after.leaving.contains(a) == b.leaving.contains(a)) }
    else and { after.areas == b.areas, after.leaving == b.leaving,
      KINDS.forall(k => if (k == r.target) after.released.get(k) == Set(r.seen) else after.released.get(k) == b.released.get(k)) }
  // answer は依頼への答え、after は確定した後の状態。
  pure def faultsOf(b: State, r: Request, answer: str, after: State, misread: Set[str]): Set[str] = {
    val same = b.areas == after.areas and b.leaving == after.leaving and b.released == after.released
    val so = alreadySo(b, r) and not(misread.contains(r.kind))
    Set(
      { name: "依頼どおりになっているのに、そう答えなかった", is: so and answer != "依頼どおりになっている" },
      { name: "成立したばかりの依頼がもう一度届いたのに、依頼どおりと答えなかった", is: and { r.byOrganizer,
        b.last.contains((r.kind, r.target, r.setTo, r.seen)), answer != "依頼どおりになっている" } },
      { name: "依頼どおりになっているのに、記録を変えた", is: so and not(same) },
      { name: "条件がそろっているのに、断った", is: not(so) and not(mustRefuse(b, r)) and (answer != "成立した" or not(onlyAsked(b, r, after))) },
      { name: "条件が欠けているのに、成立した", is: not(so) and mustRefuse(b, r) and (answer != "断った" or not(same)) },
    ).filter(f => f.is).map(f => f.name)
  }

  // 入場の業務知識「常に成り立つ条件」：一枚のチケットで入場できるエリアと、来場者が同じエリアに戻れるかを決める設定は、発売した時のまま変わらない。会場内のエリアも増えない。
  val areasKept = KINDS.forall(k => s.released.get(k).forall(at => at.areas == s.areas))
  // 入場の業務知識「常に成り立つ条件」：一枚のチケットで入場できるエリアと、来場者が同じエリアに戻れるかを決める設定は、発売した時のまま変わらない。会場内のエリアも増えない。
  val settingKept = KINDS.forall(k => s.released.get(k).forall(at =>
    at.areas.forall(a => (k == "チケット種別B" or a != "エリアA") implies at.leaving.contains(a) == s.leaving.contains(a))))
  // 入場の業務知識「エリア」：一つの開催に、会場は一つだけである。
  // 入場の業務知識「エリア」：主催者は、会場内のエリアの中に、さらにエリアを作ることはできない。
  // 入場の業務知識「エリアと退場を記録するかの設定」：まだ会場が無いのに、会場内のエリアを足そうとしている
  val oneVenue = and { not(s.areas.contains("会場X") and s.areas.contains("会場Y")), not(s.areas.contains("エリアAの中のエリア")),
    s.areas.contains("エリアA") implies hasVenue(s) }
  // 次の文を、二つの性質に分けて調べる。断る条件に当たらなければ断らず、依頼どおりの結果だけを残すことと、一つでも当たれば成立させないことである。
  // 入場の業務知識「エリアと退場を記録するかの設定」：表のどれかに当たれば、プロダクトは主催者の操作を断り、エリアも退場を記録するかの設定も変えない。どれにも当たらなければ、断らない。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、表の「どんなときに断るか」に一つでも当たれば主催者の操作を断り、どれにも当たらなければ断らない。
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに、断った"))
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに、成立した"))
  // 入場の永続化「エリアの用意の再送への応答」：依頼どおりになっていることは断らないという決まりを、エリアの用意にも当てはめる。
  val sameAnswer = not(s.faults.contains("依頼どおりになっているのに、そう答えなかった"))
  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 同じ文を、再送への応答の表を使わずに調べる。表の読み違いは、操作と性質が同じように間違うと、上の二つでは見つからないからである。
  // 成立した依頼は、その後に記録が変わっていなければ、望んだ結果が成り立ったままである。
  val resentAnswered = not(s.faults.contains("成立したばかりの依頼がもう一度届いたのに、依頼どおりと答えなかった"))
  val recordKept = not(s.faults.contains("依頼どおりになっているのに、記録を変えた"))
  // 入場の永続化「エリアの用意の再送への応答」：足すエリアのarea_idは、主催者が足し始めた時に決め、送り直すときも同じ値を使う。
  // どの依頼も、足すのはPLACESのエリアなので、それより多ければ、一つの依頼から二つ足されている。
  val addedOnce = s.areas.subseteq(PLACES)

  action add(a: str): bool = read(1, "エリアを足す", a, true, false).then(confirm(1, NOW))
  action change(a: str, setTo: bool): bool = read(1, "退場を記録するかの設定の変更", a, true, setTo).then(confirm(1, NOW))
  action release(k: str): bool = read(1, "発売", k, true, false).then(confirm(1, NOW))
  run preparedThenReleasedTest =
    init.then(add("会場X")).then(add("エリアA")).then(change("エリアA", false)).then(release("チケット種別B"))
      .expect(s.released.get("チケット種別B") == Set({ areas: Set("会場X", "エリアA"), leaving: Set("会場X") }))
  // 会場は、どちらを足してもよい。
  run otherVenueTest = init.then(add("会場Y")).then(add("エリアA")).expect(s.areas == Set("会場Y", "エリアA"))
  // チケット種別Aを発売した後でも、チケット種別Aでは入場できないエリアAの退場を記録するかの設定は変えられる。
  run otherAreaStillChangesTest =
    init.then(add("会場X")).then(add("エリアA")).then(release("チケット種別A")).then(change("エリアA", false))
      .expect(s.leaving == Set("会場X") and settingKept)
  run addMeetsReleaseTest =
    init.then(add("会場X")).then(read(2, "エリアを足す", "エリアA", true, false)).expect(s.waiting.get(2).forall(r => r.okAtRead))
      .then(release("チケット種別A")).then(confirm(2, NOW)).expect(s.areas == Set("会場X"))
  // 発売を依頼した後にエリアが増えたら断り、見直せば発売できる。
  run releaseMeetsAddTest =
    init.then(add("会場X")).then(read(2, "発売", "チケット種別A", true, false)).then(add("エリアA"))
      .then(confirm(2, NOW)).expect(s.released.get("チケット種別A") == Set())
      .then(release("チケット種別A")).expect(s.released.get("チケット種別A").forall(at => at.areas == Set("会場X", "エリアA")))
  // 会場内のエリアを足す依頼がもう一度、発売の後に届いても、断らず、エリアは増えない。
  run addedAgainTest =
    init.then(add("会場X")).then(add("エリアA")).then(release("チケット種別A")).then(add("エリアA"))
      .expect(s.areas == Set("会場X", "エリアA") and s.answer == "依頼どおりになっている")
  // 同じ設定の変更がもう一度届いても、設定は依頼した値のままである。発売の後に届いても、断らない。
  run setAgainTest =
    init.then(add("会場X")).then(change("会場X", false)).then(change("会場X", false)).expect(s.leaving == Set())
      .then(release("チケット種別A")).then(change("会場X", false)).expect(s.leaving == Set() and s.answer == "依頼どおりになっている")
  // 別の担当者が設定を戻した後に、前の変更がもう一度届くと、新しい変更として扱う。
  run setAfterChangedBackTest =
    init.then(add("会場X")).then(change("会場X", false)).then(change("会場X", true)).then(change("会場X", false)).expect(s.leaving == Set())
  run settingMeetsReleaseTest =
    init.then(add("会場X")).then(read(2, "退場を記録するかの設定の変更", "会場X", true, false)).expect(s.waiting.get(2).forall(r => r.okAtRead))
      .then(release("チケット種別A")).then(confirm(2, NOW)).expect(s.leaving == Set("会場X"))
  run twoVenuesMeetTest =
    init.then(read(1, "エリアを足す", "会場X", true, false)).then(read(2, "エリアを足す", "会場Y", true, false))
      .expect(SLOTS.forall(i => s.waiting.get(i).forall(r => r.okAtRead)))
      .then(confirm(1, NOW)).then(confirm(2, NOW)).expect(s.areas == Set("会場X"))
}
