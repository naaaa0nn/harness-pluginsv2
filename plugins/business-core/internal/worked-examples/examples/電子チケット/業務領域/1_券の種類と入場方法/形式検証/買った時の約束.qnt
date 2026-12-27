// 売り始めること、入場方法を変えること、券の中身を変えることが重なっても、買った時に示した中身と入場方法で入れるか。
// 決まりと性質：
//   入場方法の業務知識「状態不変条件1」、券の種類の業務知識「状態不変条件3」、BDD-EVENT-SETTINGS-001、004、永続化「操作が重なったとき」 → settingsFixedAfterSale、soldTermsHold
//
// 値を変えることと、売り始めることは、「読む」と「確定する」の二歩に分ける。
// 変更は、確定の時点でもう売り始めていれば拒む。売り始めは、確定の時点の値が売り場に示した値と違えば拒む。
//
// 写さないもの：どの値も「売り始めていないこと」だけで変更の可否が決まるので、入場方法は認証手段（画面と紙）で、券の中身は回数で代表させる。
// 回数は1回か2回、買う人は二人、重なる変更は一件、買うことは一歩である。
//
//   settingsFixedAfterSale 売り始めた後の認証手段と回数は、売り場に示したものと同じである
//   soldTermsHold          買った人に示した認証手段と回数は、いまも、その人が使えるものと同じである
module event_terms {
  type Terms = { methods: Set[str], uses: int }     // 認証手段と、券の回数
  pure val TERMS: Set[Terms] = tuples(Set(Set("screen"), Set("paper"), Set("screen", "paper")), Set(1, 2)).map(((m, n)) => { methods: m, uses: n })
  pure val BUYERS: Set[str] = Set("a", "b")

  type State = {
    onSale: bool,
    terms: Terms,                  // いま効いている値
    posted: Set[Terms],            // 売り場に示した値。売り始めるまでは Set()
    shown: str -> Set[Terms],      // 買った人に示した値。買っていなければ Set()
    changing: Set[Terms],          // 売り始めていないと読み終え、確定を待つ変更
    starting: Set[Terms],          // 確定を待つ売り始めが、読んで売り場に示す値
  }
  var s: State

  action init = s' = {
    onSale: false, terms: { methods: Set("screen", "paper"), uses: 1 }, posted: Set(), shown: BUYERS.mapBy(_ => Set()), changing: Set(), starting: Set(),
  }
  // 変えるのは、一度に一つの項目である。
  action readForChange(t: Terms): bool = all {
    not(s.onSale), s.changing == Set(), t.methods == s.terms.methods or t.uses == s.terms.uses, s' = { ...s, changing: Set(t) },
  }
  // 確定の時点で、もう売り始めていれば拒む。
  action confirmChange = { nondet t = s.changing.oneOf() s' = if (s.onSale) { ...s, changing: Set() } else { ...s, terms: t, changing: Set() } }
  action readForStart = all { not(s.onSale), s.starting == Set(), s' = { ...s, starting: Set(s.terms) } }
  // 確定の時点の値が、売り場に示す値と違えば拒む。
  action confirmStart = { nondet t = s.starting.oneOf() s' = if (t != s.terms) { ...s, starting: Set() } else { ...s, onSale: true, posted: Set(t), starting: Set() } }
  action buy(p: str): bool = all { s.onSale, s.shown.get(p) == Set(), s' = { ...s, shown: s.shown.set(p, s.posted) } }
  action stutter = s' = s
  action step = {
    nondet t = TERMS.oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(t), confirmChange, readForStart, confirmStart, buy(p), stutter }
  }

  val settingsFixedAfterSale = s.onSale implies s.posted == Set(s.terms)
  val soldTermsHold = BUYERS.forall(p => s.shown.get(p) != Set() implies s.shown.get(p) == Set(s.terms))

  // 前件に届く例
  // 変更が「売り始めていない」と読んだ後に、売り始めが先に確定する。後の変更は拒まれる。
  run saleConfirmsFirstTest =
    init.then(readForStart).then(readForChange({ methods: Set("screen"), uses: 1 })).then(confirmStart).then(confirmChange)
      .expect(s.onSale and s.terms.methods == Set("screen", "paper") and s.changing == Set())
  // 逆の順では、売り始めが拒まれる。読み直せば、変えた後の値で売り始められる。
  run changeConfirmsFirstTest =
    init.then(readForStart).then(readForChange({ methods: Set("screen", "paper"), uses: 2 })).then(confirmChange).then(confirmStart)
      .expect(not(s.onSale) and s.terms.uses == 2)
      .then(readForStart).then(confirmStart).then(buy("a")).expect(s.shown.get("a") == Set(s.terms))
  // BDD-EVENT-SETTINGS-001、004：売り始めた後は、認証手段も回数も変えられない。
  run tooLateToChangeTest = init.then(readForStart).then(confirmStart).then(any { readForChange({ methods: Set("screen"), uses: 1 }), readForChange({ methods: Set("screen", "paper"), uses: 2 }) }).fail()
}
