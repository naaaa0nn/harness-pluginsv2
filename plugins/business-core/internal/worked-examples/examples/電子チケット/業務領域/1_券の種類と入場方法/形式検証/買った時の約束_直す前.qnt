// 買った時の約束.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module event_terms_before {
  pure val METHODS: Set[Set[str]] = Set(Set("screen"), Set("paper"), Set("screen", "paper"))
  pure val BUYERS: Set[str] = Set("a", "b")

  type State = {
    onSale: bool,
    methods: Set[str],              // いま効いている認証手段
    posted: Set[str],               // 売り場に示した認証手段。売り始めるまでは Set()
    uses: int,                      // いま売っている券の回数
    shown: str -> (Set[str], int),  // 買った人に示した認証手段と回数。買っていなければ (Set(), 0)
    given: str -> int,              // 買った人の権利の回数
    changing: Set[Set[str]],        // 売り始めていないと読み終え、確定を待つ変更の、新しい認証手段
    starting: Set[Set[str]],        // 確定を待つ売り始めが、読んで売り場に示す認証手段
  }
  var s: State

  action init = s' = {
    onSale: false, methods: Set("screen", "paper"), posted: Set(), uses: 1,
    shown: BUYERS.mapBy(_ => (Set(), 0)), given: BUYERS.mapBy(_ => 0), changing: Set(), starting: Set(),
  }
  action readForChange(m: Set[str]): bool = all { not(s.onSale), s.changing == Set(), s' = { ...s, changing: Set(m) } }
  // 確定の時点で、もう売り始めていれば拒む。
  action confirmChange = {
    nondet m = s.changing.oneOf()
    s' = if (s.onSale) { ...s, changing: Set() } else { ...s, methods: m, changing: Set() }
  }
  action readForStart = all { not(s.onSale), s.starting == Set(), s' = { ...s, starting: Set(s.methods) } }
  // 確定の時点の値が、売り場に示す値と違えば拒む。
  action confirmStart = {
    nondet m = s.starting.oneOf()
    s' = if (m != s.methods) { ...s, starting: Set() } else { ...s, onSale: true, posted: m, starting: Set() }
  }
  // 券の中身は、いつでも変えられる。前に買った人の権利には触れない。
  action changeUses(n: int): bool = s' = { ...s, uses: n }
  action buy(p: str): bool = all {
    s.onSale, s.given.get(p) == 0,
    s' = { ...s, shown: s.shown.set(p, (s.posted, s.uses)), given: s.given.set(p, s.uses) },
  }
  action stutter = s' = s
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet m = METHODS.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(m), confirmChange, readForStart, confirmStart, changeUses(n), buy(p), stutter }
  }
  action step = stepAsAgreed

  // 変更を確定する時に、売り始めていないことを確かめない。
  action confirmChangeStale = {
    nondet m = s.changing.oneOf()
    s' = { ...s, methods: m, changing: Set() }
  }
  action stepStaleChange = {
    nondet m = METHODS.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(m), confirmChangeStale, readForStart, confirmStart, changeUses(n), buy(p), stutter }
  }
  // 売り始めを確定する時に、売り場に示した値のままかを確かめない。
  action confirmStartStale = {
    nondet m = s.starting.oneOf()
    s' = { ...s, onSale: true, posted: m, starting: Set() }
  }
  action stepStaleStart = {
    nondet m = METHODS.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(m), confirmChange, readForStart, confirmStartStale, changeUses(n), buy(p), stutter }
  }
  // 中身を変えると、売れた券にも当たる。
  action changeUsesForAll(n: int): bool = s' = { ...s, uses: n, given: BUYERS.mapBy(p => if (s.given.get(p) > 0) n else 0) }
  action stepLatestContents = {
    nondet m = METHODS.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(m), confirmChange, readForStart, confirmStart, changeUsesForAll(n), buy(p), stutter }
  }
  // 変更を読む時に、売り始めていないことを確かめない。
  action readForChangeUnchecked(m: Set[str]): bool = all { s.changing == Set(), s' = { ...s, changing: Set(m) } }
  action stepNoReadCheck = {
    nondet m = METHODS.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChangeUnchecked(m), confirmChange, readForStart, confirmStart, changeUses(n), buy(p), stutter }
  }

  val settingsFixedAfterSale = s.onSale implies s.methods == s.posted
  val soldTermsHold = BUYERS.forall(p => s.given.get(p) > 0 implies s.shown.get(p) == (s.methods, s.given.get(p)))
}
