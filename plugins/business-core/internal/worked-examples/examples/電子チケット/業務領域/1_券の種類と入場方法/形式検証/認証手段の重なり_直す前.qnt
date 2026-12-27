// 認証手段の重なり.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module entry_values_before {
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
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet c = CHANGES.oneOf()
    nondet o = Set(true, false).oneOf()
    nondet m = METHODS.oneOf()
    any { readForOffline(c, o), readForMethods(c, m), confirm(c), stutter }
  }
  action step = stepAsAgreed

  // 確定する時に、判定し直さない。直す項目だけを書く。
  action confirmOneItem(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    val o = if (x._1 == "offline") x._2 else offline
    val m = if (x._1 == "methods") x._3 else methods
    write(c, x._1, o, m)
  }
  action stepOneItem = {
    nondet c = CHANGES.oneOf()
    nondet o = Set(true, false).oneOf()
    nondet m = METHODS.oneOf()
    any { readForOffline(c, o), readForMethods(c, m), confirmOneItem(c), stutter }
  }
  // 確定する時に、スタンプが無いことだけを確かめない。
  action confirmStampUnchecked(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    val o = if (x._1 == "offline") x._2 else offline
    val m = if (x._1 == "methods") x._3 else methods
    if (m != Set() and (o implies (m.contains("paper") or m.contains("face")))) write(c, x._1, o, m) else refuse(c)
  }
  action stepStampUnchecked = {
    nondet c = CHANGES.oneOf()
    nondet o = Set(true, false).oneOf()
    nondet m = METHODS.oneOf()
    any { readForOffline(c, o), readForMethods(c, m), confirmStampUnchecked(c), stutter }
  }
  // 確定する時に、紙の QR か顔があることだけを確かめない。
  action confirmPaperUnchecked(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    val o = if (x._1 == "offline") x._2 else offline
    val m = if (x._1 == "methods") x._3 else methods
    if (m != Set() and (o implies not(m.contains("stamp")))) write(c, x._1, o, m) else refuse(c)
  }
  action stepPaperUnchecked = {
    nondet c = CHANGES.oneOf()
    nondet o = Set(true, false).oneOf()
    nondet m = METHODS.oneOf()
    any { readForOffline(c, o), readForMethods(c, m), confirmPaperUnchecked(c), stutter }
  }
  // 確定する時に、判定し直さない。読んだ時の値で、一行をまるごと書く。
  action confirmWholeRow(c: str): bool = {
    nondet x = pending.get(c).oneOf()
    write(c, x._1, x._2, x._3)
  }
  action stepWholeRow = {
    nondet c = CHANGES.oneOf()
    nondet o = Set(true, false).oneOf()
    nondet m = METHODS.oneOf()
    any { readForOffline(c, o), readForMethods(c, m), confirmWholeRow(c), stutter }
  }
  action readUnchecked(c: str, which: str, o: bool, m: Set[str]): bool = all {
    pending.get(c) == Set(),
    pending' = pending.set(c, Set((which, o, m))), offline' = offline, methods' = methods, accepted' = accepted,
  }
  // 読む時に、判定しない。
  action readForOfflineUnchecked(c: str, o: bool): bool = readUnchecked(c, "offline", o, methods)
  action readForMethodsUnchecked(c: str, m: Set[str]): bool = readUnchecked(c, "methods", offline, m)
  action stepNoReadCheck = {
    nondet c = CHANGES.oneOf()
    nondet o = Set(true, false).oneOf()
    nondet m = METHODS.oneOf()
    any { readForOfflineUnchecked(c, o), readForMethodsUnchecked(c, m), confirm(c), stutter }
  }

  val offlineAdmissionHasUsableMethods = usable(offline, methods)
  val acceptedChangesStay = accepted == (offline, methods)

  // オフライン入場を認めない変更が、後から確定した認証手段の変更で消える。
  run firstChangeLostTest =
    init.then(readForOffline("p", false)).then(readForMethods("q", Set("face")))
      .then(confirmWholeRow("p")).then(confirmWholeRow("q")).expect(offline and methods == Set("face"))
}
