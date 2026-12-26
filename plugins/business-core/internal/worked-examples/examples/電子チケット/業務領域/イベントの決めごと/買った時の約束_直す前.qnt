// 売り始めることと、決めごとを変えることが重なっても、買った時に示した中身と入り方で入れるか（直す前）。
// 数と捨てたものは「買った時の約束.qnt」と同じである。変え方だけが違う二つの案を並べる。
//
//   quint run "買った時の約束_直す前.qnt" --step=stepChangeAnytime --invariant=soldTermsHold
//     → 違反。売り始めた後も入れ方を変えられると、紙に印刷した人が入れなくなる。
//   quint run "買った時の約束_直す前.qnt" --step=stepLatestContents --invariant=soldTermsHold
//     → 違反。売れた券にも、いまの種類の中身を当てると、前に買った人の回数が変わる。
module event_terms_before {
  pure val METHODS: Set[Set[str]] = Set(Set("screen"), Set("paper"), Set("screen", "paper"))
  pure val BUYERS: Set[str] = Set("a", "b")

  var onSale: bool
  var methods: Set[str]
  var uses: int
  var shown: str -> (Set[str], int)
  var given: str -> int

  action init = all {
    onSale' = false, methods' = Set("screen", "paper"), uses' = 1,
    shown' = BUYERS.mapBy(_ => (Set(), 0)), given' = BUYERS.mapBy(_ => 0),
  }
  action startSelling = all { not(onSale), onSale' = true, methods' = methods, uses' = uses, shown' = shown, given' = given }
  action buy(p: str): bool = all {
    onSale, given.get(p) == 0, shown' = shown.set(p, (methods, uses)), given' = given.set(p, uses),
    onSale' = onSale, methods' = methods, uses' = uses,
  }
  // 案1：入り方を、売り始めた後も変える。
  action changeMethods(m: Set[str]): bool = all { methods' = m, onSale' = onSale, uses' = uses, shown' = shown, given' = given }
  // 案2：中身を変えると、売れた券にも当たる。
  action changeUsesForAll(n: int): bool = all {
    uses' = n, given' = given.keys().mapBy(p => if (given.get(p) > 0) n else 0), onSale' = onSale, methods' = methods, shown' = shown,
  }

  action step = stepChangeAnytime
  action stepChangeAnytime = {
    nondet m = METHODS.oneOf()
    nondet p = BUYERS.oneOf()
    any { startSelling, buy(p), changeMethods(m) }
  }
  action stepLatestContents = {
    nondet n = Set(1, 2).oneOf()
    nondet p = BUYERS.oneOf()
    any { startSelling, buy(p), changeUsesForAll(n) }
  }

  val soldTermsHold = BUYERS.forall(p => given.get(p) > 0 implies shown.get(p) == (methods, given.get(p)))
}
