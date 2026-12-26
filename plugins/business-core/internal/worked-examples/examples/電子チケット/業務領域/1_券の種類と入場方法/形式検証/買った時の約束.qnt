// 売り始めること、入場方法を変えること、券の中身を変えることが重なっても、買った時に示した中身と入場方法で入れるか（直した後）。
// 確かめる決まりと性質：
//   入場方法の業務知識「状態不変条件1」、BDD-EVENT-SETTINGS-001、006、016 → settingsFixedAfterSale
//   入場方法の業務知識「状態不変条件1」、券の種類の業務知識「使う値の時点」「変更」、BDD-EVENT-SETTINGS-004 → soldTermsHold
//
// 入場方法を変えることと、売り始めることは、「読む」と「確定する」の二歩に分ける。
// 変更は、確定の時点でもう売り始めていれば拒む。売り始めは、確定の時点の値が売り場に示した値と違えば拒む。
//
// 捨てたもの：入場方法は、どの値も「売り始めていないこと」だけで変更の可否が決まるので、認証手段（画面と紙）で代表させる。
// 券の中身は回数だけで1回か2回、買う人は二人、重なる変更は一件、買うことは一歩である。
//
//   settingsFixedAfterSale 売り始めた後の認証手段は、売り場に示したものと同じである
//   soldTermsHold          買った人に示した認証手段と回数は、いまも、その人が使えるものと同じである
//
//   quint verify "買った時の約束.qnt" --backend=tlc --invariants settingsFixedAfterSale soldTermsHold → 違反なし
//   quint test "買った時の約束.qnt" → 前件に届く例
module event_terms {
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
  action step = {
    nondet m = METHODS.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(m), confirmChange, readForStart, confirmStart, changeUses(n), buy(p), stutter }
  }

  val settingsFixedAfterSale = s.onSale implies s.methods == s.posted
  val soldTermsHold = BUYERS.forall(p => s.given.get(p) > 0 implies s.shown.get(p) == (s.methods, s.given.get(p)))

  // 前件に届く例
  // BDD-EVENT-SETTINGS-006：変更が読んだ後に売り始めが先に確定すると、変更は拒まれ、紙の QR は認めたままである。
  run saleConfirmsFirstTest =
    init.then(readForStart).then(readForChange(Set("screen"))).then(confirmStart).then(confirmChange)
      .expect(s.onSale and s.methods == Set("screen", "paper") and s.changing == Set())
  // BDD-EVENT-SETTINGS-016：逆の順では、売り始めが拒まれる。読み直せば、変えた後の値で売り始められる。
  run changeConfirmsFirstTest =
    init.then(readForStart).then(readForChange(Set("screen"))).then(confirmChange).then(confirmStart)
      .expect(not(s.onSale) and s.methods == Set("screen"))
      .then(readForStart).then(confirmStart).then(buy("a")).expect(s.shown.get("a")._1 == Set("screen"))
  // BDD-EVENT-SETTINGS-001：売り始めた後は、認証手段を変えられない。
  run tooLateToChangeTest = init.then(readForStart).then(confirmStart).then(readForChange(Set("screen"))).fail()
  // BDD-EVENT-SETTINGS-004：売り始めた後に中身を変えると、二人が違う回数を持つ。どちらも示したとおりである。
  run differentUsesTest =
    init.then(readForStart).then(confirmStart).then(buy("a")).then(changeUses(2)).then(buy("b"))
      .expect(s.given == Map("a" -> 1, "b" -> 2) and soldTermsHold)
}
