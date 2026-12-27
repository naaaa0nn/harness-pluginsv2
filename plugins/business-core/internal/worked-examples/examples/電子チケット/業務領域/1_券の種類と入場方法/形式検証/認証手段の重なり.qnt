// 同じエリアの、オフライン入場と認証手段を別々に変えることが重なっても、使える認証手段だけが残り、先の変更が消えないか（直した後）。
// 確かめる決まりと性質：
//   入場方法の業務知識「状態不変条件3」 → offlineAdmissionHasUsableMethods
//   BDD-EVENT-SETTINGS-015 → acceptedChangesStay
//
// 入場方法を変えることは、「読む」と「確定する」の二歩に分ける。二つの変更が、同じエリアの、違う項目を直す。
// 直す項目だけを新しい値にし、もう一つの項目は、確定の時点の値で判定し直す。
//
// 捨てたもの：売り始めること（「買った時の約束.qnt」で調べる）、外側のエリア、オフラインの入口（どの入口も本部と通信できるエリアとする）、混雑で人が倒れる危険（状態不変条件5は、項目を一つずつ見て決まるので、重なりで答えが変わらない）。
// エリアは一つで、認証手段は、画面、紙、顔、スタンプから選ぶ。
//
//   offlineAdmissionHasUsableMethods オフライン入場を認めるなら、スタンプは無く、紙の QR か顔がある。どちらでも認証手段が一つはある
//   acceptedChangesStay              どちらの項目も、その項目について最後に成立した変更の値のままである
//
//   quint verify "認証手段の重なり.qnt" --backend=tlc --invariants offlineAdmissionHasUsableMethods acceptedChangesStay → 違反なし
//   quint test "認証手段の重なり.qnt" → 前件に届く例
module entry_values {
  pure val METHODS: Set[Set[str]] = Set("screen", "paper", "face", "stamp").powerset()
  pure val CHANGES: Set[str] = Set("p", "q")

  pure def usable(allowed: bool, m: Set[str]): bool = and {
    m != Set(),
    allowed implies (not(m.contains("stamp")) and (m.contains("paper") or m.contains("face"))),
  }

  var offline: bool                  // オフライン入場を認めるか
  var methods: Set[str]              // 認証手段
  var accepted: (bool, Set[str])     // 項目ごとの、最後に成立した変更の値：(オフライン入場, 認証手段)
  // 確定を待つ変更：(直す項目, オフライン入場, 認証手段)。直さない項目には、読んだ時の値が入る。
  var pending: str -> Set[(str, bool, Set[str])]

  action init = all {
    offline' = true, methods' = Set("paper"), accepted' = (true, Set("paper")), pending' = CHANGES.mapBy(_ => Set()),
  }
  action read(c: str, which: str, o: bool, m: Set[str]): bool = all {
    pending.get(c) == Set(), usable(o, m),
    pending' = pending.set(c, Set((which, o, m))), offline' = offline, methods' = methods, accepted' = accepted,
  }
  action readForOffline(c: str, o: bool): bool = read(c, "offline", o, methods)
  action readForMethods(c: str, m: Set[str]): bool = read(c, "methods", offline, m)

  // 変更が成立する。直すと求めた項目の値だけを、成立した値として控える。
  action write(c: str, which: str, o: bool, m: Set[str]): bool = all {
    offline' = o, methods' = m, pending' = pending.set(c, Set()),
    accepted' = if (which == "offline") (o, accepted._2) else (accepted._1, m),
  }
  action refuse(c: str): bool = all { offline' = offline, methods' = methods, accepted' = accepted, pending' = pending.set(c, Set()) }
  // もう一つの項目は、確定の時点の値を使う。合わなければ拒む。
  action confirm(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    val o = if (x._1 == "offline") x._2 else offline
    val m = if (x._1 == "methods") x._3 else methods
    if (usable(o, m)) write(c, x._1, o, m) else refuse(c)
  }
  action stutter = all { offline' = offline, methods' = methods, accepted' = accepted, pending' = pending }
  action step = {
    nondet c = CHANGES.oneOf()
    nondet o = Set(true, false).oneOf()
    nondet m = METHODS.oneOf()
    any { readForOffline(c, o), readForMethods(c, m), confirm(c), stutter }
  }

  val offlineAdmissionHasUsableMethods = usable(offline, methods)
  val acceptedChangesStay = accepted == (offline, methods)

  // 前件に届く例
  // BDD-EVENT-SETTINGS-015：オフライン入場を認めない変更が先に確定し、認証手段を顔にする変更も成立する。先の変更は残る。
  run bothAcceptedTest =
    init.then(readForOffline("p", false)).then(readForMethods("q", Set("face")))
      .then(confirm("p")).then(confirm("q")).expect(not(offline) and methods == Set("face"))
  // オフライン入場を認めることと、スタンプを入れることが重なると、後の変更は拒まれる。
  run bothItemsTest =
    init.then(readForOffline("p", false)).then(confirm("p"))
      .then(readForOffline("p", true)).then(readForMethods("q", Set("paper", "stamp")))
      .then(confirm("p")).then(confirm("q")).expect(offline and methods == Set("paper") and pending.get("q") == Set())
}
