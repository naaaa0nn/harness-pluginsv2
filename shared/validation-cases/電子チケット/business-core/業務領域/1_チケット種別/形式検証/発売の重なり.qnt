// 一つのチケット種別に、登録、修正、削除、発売、開催の日時の変更の依頼が、二件まで重なる。開催の中止と、時刻の進みが間に入る。
// 検証する資料：チケット種別の業務知識、チケット種別の永続化、開催の中止の業務連携。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 操作の条件の注釈は、「どんなときに断るか」の文を転記したものである。式は、その文に当たらないことを表す。
// 終わった操作は何度でも依頼できるので、同じ依頼が二度届く場合も、間に別の内容へ変わった後に前の依頼が届く場合も含む。
module release_overlap {
  type Terms = { price: int, areas: Set[str], saleLimit: int, personLimit: int }
  pure val FIRST = { price: 1000, areas: Set("会場", "エリアA"), saleLimit: 10, personLimit: 2 }
  // 修正で依頼する内容。販売条件の四つの項目のどれにも、その一つだけが違う組がある。価格だけが違うのは、EDITED と NARROWER である。
  pure val EDITED = { ...FIRST, price: 2000, areas: Set("会場") }
  pure val NARROWER = { ...FIRST, areas: Set("会場") }
  pure val MORE_SOLD = { ...FIRST, saleLimit: 11 }
  pure val MORE_HELD = { ...FIRST, personLimit: 3 }
  pure val CHOICES = Set(FIRST, EDITED, NARROWER, MORE_SOLD, MORE_HELD)
  pure val SLOTS = Set(1, 2)

  // kind は「登録」「修正」「削除」「発売」「開催の日時の変更」。
  // terms と day は、発売では主催者が見た発売内容、登録、修正、日時の変更では依頼した値である。使わないところは FIRST と 0 にする。
  type Request = { kind: str, terms: Terms, day: int, okAtRead: bool }
  type Release = { terms: Terms, day: int, at: int }
  type State = {
    registered: bool,              // チケット種別が登録されているか
    terms: Terms,                  // 登録してある条件。登録されていなければ FIRST
    day: int,                      // 開催の日時。0は、まだ決まっていない
    clock: int,                    // 今の時刻。日時が d の開催の販売期間は、時刻 d に終わる
    released: Set[Release],        // 発売した時の条件と日時と時刻。発売する前は空
    cancelled: bool,
    waiting: int -> Set[Request],  // 確定を待つ依頼
    answer: str,                   // 直前の確定への答え。「成立した」「依頼どおりになっている」「断った」。ほかの操作の後は空
    last: Set[(str, Terms, int)],  // 検査用。最後に成立した依頼。その後に記録は変わっていない
    faults: Set[str],              // 検査用。直前の確定の前と後を比べて見つけた、決まりと違う結果
  }
  // 条件を外す所。misread に入る操作は、再送への応答の表を、操作でも性質でも読み違える。asRead に入る操作は、読んだ時の答えで決める。unseen に入る項目は、主催者が見た発売内容から変わったかを比べない。
  type Rule = { asRead: Set[str], unseen: Set[str], late: bool, afterCancel: bool, refuseTwice: bool, releaseAgain: bool,
    registerAgain: bool, cancelFreezes: bool, misread: Set[str] }
  pure val NOW = { asRead: Set(), unseen: Set(), late: false, afterCancel: false, refuseTwice: false, releaseAgain: false,
    registerAgain: false, cancelFreezes: false, misread: Set() }
  var s: State

  pure val START = { registered: false, terms: FIRST, day: 0, clock: 0, released: Set(), cancelled: false,
    waiting: SLOTS.mapBy(_ => Set()), answer: "", last: Set(), faults: Set() }
  action init = s' = START

  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者は、自分が確認した発売内容のままチケット種別を発売する。
  def asSeen(r: Request, unseen: Set[str]): bool = and {
    unseen.contains("価格") or r.terms.price == s.terms.price,
    unseen.contains("入場できるエリア") or r.terms.areas == s.terms.areas,
    unseen.contains("販売枚数") or r.terms.saleLimit == s.terms.saleLimit,
    unseen.contains("保有上限枚数") or r.terms.personLimit == s.terms.personLimit,
    unseen.contains("開催の日時") or r.day == s.day,
  }
  // ほかの操作と時刻で変わる条件だけを見る。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別が発売されている。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：発売したチケット種別がある
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時か、販売条件の四つの項目のどれかが決まっていない。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催が中止されている
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：販売期間の終了時刻になっている。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が見た発売内容から変わっている。
  def fits(r: Request, rule: Rule): bool = and {
    s.released == Set(),
    Set("修正", "削除", "発売").contains(r.kind) implies s.registered,
    r.kind == "登録" implies (not(s.registered) or rule.registerAgain),
    rule.cancelFreezes implies not(s.cancelled),
    r.kind == "発売" implies and { s.day > 0, not(s.cancelled) or rule.afterCancel, rule.late or s.clock < s.day, asSeen(r, rule.unseen) },
  }
  // もう、依頼した人の望んだ結果になっているか。
  // チケット種別の永続化「再送への応答」：主催者が見た発売内容のまま、もう発売されている。
  // チケット種別の永続化「再送への応答」：登録を始めた時に決めたtype_idのチケット種別が、もうある
  // チケット種別の永続化「再送への応答」：販売条件の四つの項目が、依頼した内容と同じである
  // チケット種別の永続化「再送への応答」：そのチケット種別が、もう無い
  // チケット種別の永続化「再送への応答」：開催の日時が、依頼した日時と同じである
  def isSo(r: Request): bool =
    if (r.kind == "発売") s.released.exists(x => x.terms == r.terms and x.day == r.day)
    else if (r.kind == "登録") s.registered
    else if (r.kind == "修正") s.registered and s.terms == r.terms
    else if (r.kind == "削除") not(s.registered)
    else s.day == r.day

  // 発売では、主催者が今の発売内容を見て依頼する。
  action read(i: int, kind: str, terms: Terms, day: int): bool = {
    val r = { kind: kind, okAtRead: false, terms: if (kind == "発売") s.terms else terms, day: if (kind == "発売") s.day else day }
    all { s.waiting.get(i) == Set(), kind == "発売" implies s.registered,
      s' = { ...s, answer: "", faults: Set(), waiting: s.waiting.set(i, Set({ ...r, okAtRead: fits(r, NOW) })) } }
  }
  // 依頼どおりになっているかを、先に見る。読んだ時の事実で答えず、確かめ直すことと残すことを、一つの操作で行う。
  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // チケット種別の永続化「保存の保証」：一緒に確定すること：登録と修正では、チケット種別の一行と、入場できるエリアの全部の行。
  action confirm(i: int, rule: Rule): bool = {
    nondet r = s.waiting.get(i).oneOf()
    val done = isSo(r) and not(rule.misread.contains(r.kind))
    val again = done and or { rule.releaseAgain and r.kind == "発売", rule.registerAgain and r.kind == "登録" and s.released == Set() }
    val so = done and not(rule.refuseTwice) and not(again)
    val ok = not(so) and (again or (if (rule.asRead.contains(r.kind)) r.okAtRead else fits(r, rule)))
    val rest = { ...s, waiting: s.waiting.set(i, Set()), faults: Set() }
    val after = if (not(ok)) rest
      else if (r.kind == "発売") { ...rest, released: Set({ terms: s.terms, day: s.day, at: s.clock }) }
      else if (r.kind == "登録") { ...rest, registered: true, terms: r.terms }
      else if (r.kind == "修正") { ...rest, terms: r.terms }
      else if (r.kind == "削除") { ...rest, registered: false, terms: FIRST }
      else { ...rest, day: r.day }
    val answer = if (so) "依頼どおりになっている" else if (ok) "成立した" else "断った"
    s' = { ...after, answer: answer, last: if (ok) Set((r.kind, r.terms, r.day)) else s.last, faults: faultsOf(s, r, answer, after, rule.misread) }
  }
  // 開催を中止する。条件は開催の中止の業務連携が定めるので、ここではいつでも起こりうることとして入れた。
  action cancel = all { not(s.cancelled), s' = { ...s, cancelled: true, answer: "", faults: Set() } }
  action timePasses = all { s.clock < 2, s' = { ...s, clock: s.clock + 1, answer: "", faults: Set() } }

  action stepWith(rule: Rule): bool = {
    nondet i = SLOTS.oneOf()
    nondet terms = CHOICES.oneOf()
    nondet day = Set(1, 2).oneOf()
    any { read(i, "登録", FIRST, 0), read(i, "修正", terms, 0), read(i, "削除", FIRST, 0), read(i, "発売", FIRST, 0),
      read(i, "開催の日時の変更", FIRST, day), confirm(i, rule), cancel, timePasses, s' = s }
  }
  action step = stepWith(NOW)

  // ---- 性質 ----
  // 上の操作の条件を使わず、決まりの文から別に書く。同じ式で正誤を決めると、式が文と違っていても見つからないからである。
  // 確定する直前の状態 b に、依頼 r を断る理由があるか。
  pure def mustRefuse(b: State, r: Request): bool = {
    val onSale = b.released.size() > 0
    or {
      // チケット種別の業務知識「発売後の変更と削除」：主催者は、発売したチケット種別の販売条件を変えたり、発売したチケット種別を削除したりできない。
      Set("登録", "修正", "削除").contains(r.kind) and onSale,
      // チケット種別の業務知識「発売後の変更と削除」：開催のチケット種別を一つでも発売した後は、開催の日時も変えられない。
      r.kind == "開催の日時の変更" and onSale,
      // 直すチケット種別か、発売するチケット種別が無い。
      Set("修正", "発売").contains(r.kind) and not(b.registered),
      // チケット種別の業務知識「登録・変更・削除・発売の条件」：そのチケット種別がもう発売されている。
      r.kind == "発売" and onSale,
      // チケット種別の業務知識「登録・変更・削除・発売の条件」：開催の日時か、販売条件の四つの項目のどれかが決まっていない。
      r.kind == "発売" and b.day == 0,
      // 開催の中止の業務連携「許さない状態の組み合わせ」：中止された開催では、チケット種別の発売もチケットの購入も成立しない。
      r.kind == "発売" and b.cancelled,
      // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、販売期間の終了時刻ちょうどから発売を断る。
      r.kind == "発売" and b.day <= b.clock,
      // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が確認した発売内容からいずれかの項目が変わっていれば、プロダクトは発売を断る。
      r.kind == "発売" and (r.terms != b.terms or r.day != b.day),
    }
  }
  // 依頼した人の望んだ結果が、確定する直前の状態 b で、もう成り立っているか。求めることごとに、表の一行を書く。
  pure def alreadySo(b: State, r: Request): bool = or {
    r.kind == "登録" and b.registered,
    r.kind == "修正" and b.registered and r.terms.price == b.terms.price and r.terms.areas == b.terms.areas
      and r.terms.saleLimit == b.terms.saleLimit and r.terms.personLimit == b.terms.personLimit,
    r.kind == "削除" and not(b.registered),
    r.kind == "開催の日時の変更" and b.day == r.day,
    r.kind == "発売" and b.released.map(x => (x.terms, x.day)) == Set((r.terms, r.day)),
  }
  // 確定した後に残っているはずの、チケット種別、日時、発売の記録。
  pure def asked(b: State, r: Request): (Set[Terms], int, Set[Release]) = {
    val old = if (b.registered) Set(b.terms) else Set()
    if (r.kind == "登録" or r.kind == "修正") (Set(r.terms), b.day, Set())
    else if (r.kind == "削除") (Set(), b.day, Set())
    else if (r.kind == "開催の日時の変更") (old, r.day, Set())
    else (Set(r.terms), r.day, Set({ terms: r.terms, day: r.day, at: b.clock }))
  }
  pure def kept(x: State): (Set[Terms], int, Set[Release]) = (if (x.registered) Set(x.terms) else Set(), x.day, x.released)
  // answer は依頼への答え、after は確定した後の状態。
  pure def faultsOf(b: State, r: Request, answer: str, after: State, misread: Set[str]): Set[str] = {
    val so = alreadySo(b, r) and not(misread.contains(r.kind))
    val same = kept(after) == kept(b)
    Set(
      { name: "依頼どおりになっているのに、そう答えなかった", is: so and answer != "依頼どおりになっている" },
      { name: "成立したばかりの依頼がもう一度届いたのに、依頼どおりと答えなかった", is: b.last.contains((r.kind, r.terms, r.day)) and answer != "依頼どおりになっている" },
      { name: "依頼どおりになっているのに、記録を変えた", is: so and not(same) },
      { name: "条件がそろっているのに、断った", is: not(so) and not(mustRefuse(b, r)) and (answer != "成立した" or kept(after) != asked(b, r)) },
      { name: "条件が欠けているのに、成立した", is: not(so) and mustRefuse(b, r) and (answer != "断った" or not(same)) },
    ).filter(f => f.is).map(f => f.name)
  }

  // チケット種別の業務知識「常に成り立つ条件」：発売したチケット種別の販売条件と、その開催の日時は、発売した時のまま変わらない。
  // チケット種別の業務知識「発売後の変更と削除」：主催者は、発売したチケット種別の販売条件を変えたり、発売したチケット種別を削除したりできない。
  val termsKept = s.released.forall(r => s.registered and r.terms == s.terms)
  // チケット種別の業務知識「常に成り立つ条件」：発売したチケット種別の販売条件と、その開催の日時は、発売した時のまま変わらない。
  val dayKept = s.released.forall(r => r.day == s.day)
  // チケット種別の永続化「保存の保証」：一緒に確定すること：登録と修正では、チケット種別の一行と、入場できるエリアの全部の行。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：発売できるのは販売条件がそろった後である。
  // 発売した時の条件が、主催者が依頼した組のどれかであるかを調べる。
  val termsWhole = s.released.forall(r => CHOICES.contains(r.terms) and r.day > 0)
  // 次の文を、二つの性質に分けて調べる。断る条件に当たらなければ断らず、依頼どおりの結果だけを残すことと、一つでも当たれば成立させないことである。
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、表の「どんなときに断るか」に一つでも当たれば主催者の操作を断り、どれにも当たらなければ断らない。
  val acceptedWhenOk = not(s.faults.contains("条件がそろっているのに、断った"))
  val refusedWhenNot = not(s.faults.contains("条件が欠けているのに、成立した"))
  // 次の文を、二つの性質に分けて調べる。そう答えることと、前にある記録を変えないことである。
  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  val sameAnswer = not(s.faults.contains("依頼どおりになっているのに、そう答えなかった"))
  // 同じ文を、再送への応答の表を使わずに調べる。表の読み違いは、操作と性質が同じように間違うと、上の二つでは見つからないからである。
  // 成立した依頼は、その後に記録が変わっていなければ、望んだ結果が成り立ったままである。
  val resentAnswered = not(s.faults.contains("成立したばかりの依頼がもう一度届いたのに、依頼どおりと答えなかった"))
  val recordKept = not(s.faults.contains("依頼どおりになっているのに、記録を変えた"))

  action register = read(1, "登録", FIRST, 0).then(confirm(1, NOW))
  action edit(terms: Terms): bool = read(1, "修正", terms, 0).then(confirm(1, NOW))
  action remove = read(1, "削除", FIRST, 0).then(confirm(1, NOW))
  action decide(day: int): bool = read(1, "開催の日時の変更", FIRST, day).then(confirm(1, NOW))
  action release = read(1, "発売", FIRST, 0).then(confirm(1, NOW))
  action begin = s' = START
  action ready = begin.then(register).then(decide(1))
  run changedThenReleasedTest = ready.then(edit(EDITED)).then(decide(2)).then(release).expect(s.released == Set({ terms: EDITED, day: 2, at: 0 }))
  // 見た後に条件が直されたら断り、見直せば発売できる。販売枚数か保有上限枚数だけが変わっても、同じである。
  run editMeetsReleaseTest = ready.then(read(2, "発売", FIRST, 0)).then(edit(EDITED)).then(confirm(2, NOW)).expect(s.released == Set())
    .then(release).expect(s.released == Set({ terms: EDITED, day: 1, at: 0 }))
  run saleLimitMeetsReleaseTest = ready.then(read(2, "発売", FIRST, 0)).then(edit(MORE_SOLD)).then(confirm(2, NOW)).expect(s.released == Set())
  run personLimitMeetsReleaseTest = ready.then(read(2, "発売", FIRST, 0)).then(edit(MORE_HELD)).then(confirm(2, NOW)).expect(s.released == Set())
  run releaseMeetsEditTest = ready.then(read(2, "修正", EDITED, 0)).expect(s.waiting.get(2).forall(r => r.okAtRead)).then(release)
    .then(confirm(2, NOW)).expect(s.terms == FIRST)
  run releaseMeetsRemoveTest = ready.then(read(2, "削除", FIRST, 0)).expect(s.waiting.get(2).forall(r => r.okAtRead)).then(release)
    .then(confirm(2, NOW)).expect(s.registered)
  run releaseMeetsDayTest = ready.then(read(2, "開催の日時の変更", FIRST, 2)).expect(s.waiting.get(2).forall(r => r.okAtRead)).then(release)
    .then(confirm(2, NOW)).expect(s.day == 1)
  run cancelMeetsReleaseTest = ready.then(read(1, "発売", FIRST, 0)).then(cancel).expect(s.waiting.get(1).forall(r => r.okAtRead))
    .then(confirm(1, NOW)).expect(s.released == Set())
  run endMeetsReleaseTest = ready.then(read(1, "発売", FIRST, 0)).then(timePasses).expect(s.waiting.get(1).forall(r => r.okAtRead))
    .then(confirm(1, NOW)).expect(s.released == Set())
  // 販売期間が終わった後に、同じ発売がもう一度届いても、発売した時刻は変わらない。
  run releasedTwiceTest = ready.then(release).then(timePasses).then(release).expect(s.released == Set({ terms: FIRST, day: 1, at: 0 }) and s.answer == "依頼どおりになっている")
  // 登録した後に別の担当者が直してから、同じ登録がもう一度届いても、直した条件のままである。
  run registeredAgainTest = ready.then(edit(MORE_SOLD)).then(register).expect(s.terms == MORE_SOLD and s.answer == "依頼どおりになっている")
}
