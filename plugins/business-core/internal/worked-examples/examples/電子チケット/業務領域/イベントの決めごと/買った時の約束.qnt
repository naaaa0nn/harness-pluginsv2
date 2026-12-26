// 売り始めることと、決めごとを変えることが重なっても、買った時に示した中身と入り方で入れるか（直した後）。
// 確かめる決まり：入り方の業務知識「状態不変条件1」「変更」、券の種類の業務知識「使う値の時点」「変更」。
//
// 捨てたもの：外側のエリア、一人の上限、値段。入れ方は画面と紙の二つ、券の中身は回数だけで1回か2回、買う人は二人である。
// 入り方は、入口に並ぶ全員に同じ値が効く。券の中身は、買った人ごとに持てる。
//
//   soldTermsHold 買った人に示した入れ方と回数は、いまも、その人が使えるものと同じである
//
//   quint verify "買った時の約束.qnt" --backend=tlc --invariants soldTermsHold → 違反なし
//   quint test "買った時の約束.qnt"                                          → 前件に届く例
module event_terms {
  pure val METHODS: Set[Set[str]] = Set(Set("screen"), Set("paper"), Set("screen", "paper"))
  pure val BUYERS: Set[str] = Set("a", "b")

  var onSale: bool
  var methods: Set[str]             // いま効いている入れ方
  var uses: int                     // いま売っている券の回数
  var shown: str -> (Set[str], int) // 買った人に示した入れ方と回数。買っていなければ (Set(), 0)
  var given: str -> int             // 買った人の権利の回数

  action init = all {
    onSale' = false, methods' = Set("screen", "paper"), uses' = 1,
    shown' = BUYERS.mapBy(_ => (Set(), 0)), given' = BUYERS.mapBy(_ => 0),
  }
  // 入り方は、売り始める前だけ変えられる。
  action changeMethods(m: Set[str]): bool = all {
    not(onSale), methods' = m, onSale' = onSale, uses' = uses, shown' = shown, given' = given,
  }
  // 券の中身は、いつでも変えられる。前に買った人の権利には触れない。
  action changeUses(n: int): bool = all {
    uses' = n, onSale' = onSale, methods' = methods, shown' = shown, given' = given,
  }
  action startSelling = all { not(onSale), onSale' = true, methods' = methods, uses' = uses, shown' = shown, given' = given }
  action buy(p: str): bool = all {
    onSale, given.get(p) == 0, shown' = shown.set(p, (methods, uses)), given' = given.set(p, uses),
    onSale' = onSale, methods' = methods, uses' = uses,
  }
  action step = {
    nondet m = METHODS.oneOf()
    nondet n = Set(1, 2).oneOf()
    nondet p = BUYERS.oneOf()
    any { changeMethods(m), changeUses(n), startSelling, buy(p) }
  }

  val soldTermsHold = BUYERS.forall(p => given.get(p) > 0 implies shown.get(p) == (methods, given.get(p)))

  // 前件に届く例
  // 売り始めた後に中身を変えると、二人が違う回数を持つ。どちらも示したとおりである。
  run differentUsesTest =
    init.then(startSelling).then(buy("a")).then(changeUses(2)).then(buy("b"))
      .expect(given == Map("a" -> 1, "b" -> 2) and soldTermsHold)
  // 売り始める前なら、入れ方を変えて売れる。
  run changedBeforeSaleTest =
    init.then(changeMethods(Set("screen"))).then(startSelling).then(buy("a")).expect(shown.get("a")._1 == Set("screen"))
  // 売り始めた後は、入れ方を変えられない。
  run tooLateToChangeTest = init.then(startSelling).then(changeMethods(Set("screen"))).fail()
}
