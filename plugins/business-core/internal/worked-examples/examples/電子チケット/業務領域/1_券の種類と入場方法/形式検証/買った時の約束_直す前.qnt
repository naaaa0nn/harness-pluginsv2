// 買った時の約束.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module event_terms_before {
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
  action stepAsAgreed = {
    nondet t = TERMS.oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(t), confirmChange, readForStart, confirmStart, buy(p), stutter }
  }
  action step = stepAsAgreed
  // 変更を確定する時に、売り始めていないことを確かめない。
  action confirmChangeStale = { nondet t = s.changing.oneOf() s' = { ...s, terms: t, changing: Set() } }
  action stepStaleChange = {
    nondet t = TERMS.oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(t), confirmChangeStale, readForStart, confirmStart, buy(p), stutter }
  }
  // 売り始めを確定する時に、売り場に示した値のままかを確かめない。
  action confirmStartStale = { nondet t = s.starting.oneOf() s' = { ...s, onSale: true, posted: Set(t), starting: Set() } }
  action stepStaleStart = {
    nondet t = TERMS.oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChange(t), confirmChange, readForStart, confirmStartStale, buy(p), stutter }
  }
  // 変更を読む時に、売り始めていないことを確かめない。
  action readForChangeUnchecked(t: Terms): bool = all { s.changing == Set(), s' = { ...s, changing: Set(t) } }
  action stepNoReadCheck = {
    nondet t = TERMS.oneOf()
    nondet p = BUYERS.oneOf()
    any { readForChangeUnchecked(t), confirmChange, readForStart, confirmStart, buy(p), stutter }
  }

  val settingsFixedAfterSale = s.onSale implies s.posted == Set(s.terms)
  val soldTermsHold = BUYERS.forall(p => s.shown.get(p) != Set() implies s.shown.get(p) == Set(s.terms))
}
