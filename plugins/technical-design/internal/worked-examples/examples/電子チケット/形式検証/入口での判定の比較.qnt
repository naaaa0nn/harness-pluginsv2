// 設計の参照先 [判定方式の比較](../設計パターンの比較.md#パターン)。
// 会場の入口で「入れてよい」をどこで判定するか。三つのパターンに、同じ条件と同じ失敗を当てて比べる。
// 条件（どのパターンも同じ性質で判定する）と、もとになる業務の決まりか要件：
//   neverMoreThanListed  「一つの入口で使った回数は、名簿の残りの回数以下である」
//   everyEntryKept       「入口が入れた入場を、一件も失わない」。記録が、どこかに残る
//   sameAnswerWhenCut    同じ状況の人への答えが、通信の有無で変わらない
// 条件にしないもの：
//   neverUsedAtBothGates 同じ1回を二つの入口で使えない。業務は、後で片付ければよいと決めている。パターンの違いとして見る
// 失敗：通信が切れる、応答だけが失われる、同じ尋ねがもう一度届く、入口の端末が書き込みの途中で壊れる、判定する相手の機器が壊れる。
// 条件、状態、失敗、操作はこのファイルで一度だけ書き、パターンは Pattern の値だけで区別する。
// 捨てたもの：窓口係が券を探して入れること、先の入場は別の人だったと決めて入れること、時刻、別の権利、本部への最後の取り込み。入口は二つ、権利は一つで名簿の残りは1回、入口ごとに券を2回まで見せる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepTerminal --invariants neverMoreThanListed everyEntryKept sameAnswerWhenCut → 違反なし。端末方式
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepTerminal --invariants neverUsedAtBothGates
//     → 違反。端末方式は、同じ1回を二つの入口で使える。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepTerminalNoCopy --invariants neverMoreThanListed
//     → 違反。端末方式から媒体への控えを外すと、端末が壊れた後、同じ入口で二度入れる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepHq --invariants neverMoreThanListed everyEntryKept neverUsedAtBothGates → 違反なし。本部方式
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepHq --invariants sameAnswerWhenCut
//     → 違反。本部方式は、通信が切れると、残りのある人が入れずに待つ。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepHqNotDurable --invariants neverMoreThanListed
//     → 違反。本部方式から確定記録の保護を外すと、本部の機器が壊れた後、同じ1回で二度入れる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenue --invariants neverMoreThanListed
//     → 違反。会場内サーバー方式は、端末が、通信の切れている間に入れた人を、つながった後のサーバーが知らずにもう一度入れる。サーバーが壊れて記録を失った後も同じである。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueKept --invariants neverMoreThanListed
//     → 違反。サーバーが記録を一度も失わなくても、通信が切れるだけで起きる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueKept --invariants everyEntryKept
//     → 違反。サーバーが記録を一度も失わなくても、切れている間に入れた端末が壊れると、記録が無くなる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueKept --invariants sameAnswerWhenCut
//     → 違反。サーバーが記録を一度も失わなくても、つながっていれば断る人を、切れていれば入れる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueKeptCopied --invariants neverMoreThanListed
//     → 違反。サーバーが記録を一度も失わず、端末と媒体に控えがあっても残る。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenue --invariants everyEntryKept
//     → 違反。会場内サーバー方式は、サーバーが壊れると、入れた人の記録が無くなる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueCopied --invariants everyEntryKept → 違反なし。端末と媒体に控えを足した
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueCopied --invariants neverMoreThanListed
//     → 違反。控えを足しても、切れている間の入場を渡す前や、サーバーを替えた後は、サーバーが知らずに入れる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueChecked --invariants neverMoreThanListed everyEntryKept → 違反なし。端末の記録での確認も足した
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueChecked --invariants sameAnswerWhenCut
//     → 違反。つながっていれば断る人を、切れていれば入れる。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueChecked --invariants neverUsedAtBothGates
//     → 違反。控えと確認を足しても、切れている間は、同じ1回を二つの入口で使える。
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueOwn --invariants neverMoreThanListed everyEntryKept sameAnswerWhenCut → 違反なし。もう一つの入口の記録を使わない
//   quint verify "入口での判定の比較.qnt" --backend=tlc --step=stepVenueOwnNoCopy --invariants neverMoreThanListed
//     → 違反。もう一つの入口の記録を使わなくても、端末と媒体への控えは省けない。
//   quint test "入口での判定の比較.qnt" → 三つのパターンで、入場と復旧が最後まで終わる例
module gate_patterns {
  type Pattern = {
    center: str,          // 名簿と記録で判定する、入口の外の相手。none（置かない）、hq（本部）、venue（会場のサーバー）
    whenCut: str,         // 相手と通信できないとき。own（入口の端末が判定する）、wait（つながるまで待ってもらう）
    copies: bool,         // 「入れてよい」と表示する前に、媒体と端末の両方へ書く
    ownFirst: bool,       // 相手に尋ねる前に、端末の中の自分の記録でも残りを確かめる
    othersUsed: bool,     // 判定に、もう一つの入口の記録も使う
    centerDurable: bool,  // 相手の機器が壊れても、確定した記録が残る
  }
  // 端末方式：入口の端末が、名簿と自分の記録だけで判定する。
  pure val TERMINAL: Pattern = { center: "none", whenCut: "own", copies: true, ownFirst: false, othersUsed: false, centerDurable: true }
  // 本部方式：すべてを本部で判定する。入口の端末は、読み取って尋ねるだけである。
  pure val HQ: Pattern = { center: "hq", whenCut: "wait", copies: false, ownFirst: false, othersUsed: true, centerDurable: true }
  // 会場内サーバー方式：会場のサーバーが判定する。切れた時は、入口の端末が自分の記録で判定する。
  pure val VENUE: Pattern = { center: "venue", whenCut: "own", copies: false, ownFirst: false, othersUsed: true, centerDurable: false }
  // 会場内サーバー方式に、仕組みを一つずつ足したもの。端末と媒体への控え、端末の記録での確認、もう一つの入口の記録を使わないこと、の順に足す。
  pure val VENUE_COPIED: Pattern = { ...VENUE, copies: true }
  pure val VENUE_CHECKED: Pattern = { ...VENUE_COPIED, ownFirst: true }
  pure val VENUE_OWN: Pattern = { ...VENUE_CHECKED, othersUsed: false }

  type Entry = { gate: str, seq: int }      // 入口の名前と、通し番号
  type Answer = { here: bool, elsewhere: bool, linked: bool, says: str }   // says は yes、no、wait
  pure val GATES: Set[str] = Set("down", "up")   // 川下口と川上口。名簿の残りは、どちらも1回
  pure val ENTRIES: Set[Entry] = tuples(GATES, Set(1, 2)).map(((g, n)) => { gate: g, seq: n })
  pure val other: str -> str = Map("down" -> "up", "up" -> "down")

  var linked: str -> bool          // 入口と、判定する相手の通信
  var center: Set[Entry]           // 判定する相手の、確定した記録
  var device: str -> Set[Entry]    // 入口の端末の中の記録
  var medium: str -> Set[Entry]    // 入口の媒体の記録
  var seq: str -> int              // いまの一件の番号
  var stage: str -> str            // none、read（券を読んだ）、toMedium、toDevice（書く途中）、shown（「入れてよい」を表示した）
  var passed: Entry -> int         // その一件で、実際に通した人数
  var answers: Set[Answer]         // これまでに示した答え（検査のためだけに持つ）

  action init = all {
    linked' = GATES.mapBy(_ => true), center' = Set(), device' = GATES.mapBy(_ => Set()), medium' = GATES.mapBy(_ => Set()),
    seq' = GATES.mapBy(_ => 0), stage' = GATES.mapBy(_ => "none"), passed' = ENTRIES.mapBy(_ => 0), answers' = Set(),
  }
  def current(g: str): Entry = { gate: g, seq: seq.get(g) }
  // どこかに確定しているか、実際に通した入場
  def happened(g: str): Set[Entry] =
    ENTRIES.filter(e => e.gate == g and e != current(g) and (passed.get(e) > 0 or center.union(device.get(g)).union(medium.get(g)).contains(e)))
  def answerOf(g: str, says: str): Answer = { here: happened(g) != Set(), elsewhere: happened(other.get(g)) != Set() or
    (seq.get(other.get(g)) > 0 and center.union(device.get(other.get(g))).union(medium.get(other.get(g))).union(ENTRIES.filter(e => passed.get(e) > 0)).contains(current(other.get(g)))),
    linked: linked.get(g), says: says }
  action keepStores = all { center' = center, device' = device, medium' = medium }

  // 係が券を読む。同じ権利の画面と紙を、同じ入口でも、もう一つの入口でも見せられる。
  action read(g: str): bool = all {
    stage.get(g) == "none", seq.get(g) < 2, seq' = seq.setBy(g, n => n + 1), stage' = stage.set(g, "read"),
    linked' = linked, keepStores, passed' = passed, answers' = answers,
  }
  // 入口の端末が、名簿と、端末の中の自分の記録で判定する。
  action judgeHere(p: Pattern, g: str): bool = {
    val ok = device.get(g).exclude(Set(current(g))) == Set()
    all {
      stage.get(g) == "read", p.center == "none" or (not(linked.get(g)) and p.whenCut == "own"),
      stage' = stage.set(g, if (not(ok)) "none" else if (p.copies) "toMedium" else "toDevice"), answers' = answers.union(Set(answerOf(g, if (ok) "yes" else "no"))),
      seq' = seq, linked' = linked, keepStores, passed' = passed,
    }
  }
  // 相手が判定し、入場の記録を確定する。lost なら、応答だけが失われ、同じ一件をもう一度尋ねる。
  action judgeAtCenter(p: Pattern, g: str, lost: bool): bool = {
    val seen = if (p.othersUsed) center else center.filter(e => e.gate == g)
    val ok = center.contains(current(g)) or (seen == Set() and (p.ownFirst implies device.get(g).exclude(Set(current(g))) == Set()))
    all {
      stage.get(g) == "read", p.center != "none", linked.get(g),
      center' = if (ok) center.union(Set(current(g))) else center, device' = device, medium' = medium,
      stage' = if (lost) stage else stage.set(g, if (not(ok)) "none" else if (p.copies) "toMedium" else "shown"),
      answers' = if (lost) answers else answers.union(Set(answerOf(g, if (ok) "yes" else "no"))),
      seq' = seq, linked' = linked, passed' = passed,
    }
  }
  // 相手に確かめられないので、待ってもらう。
  action wait(p: Pattern, g: str): bool = all {
    stage.get(g) == "read", p.center != "none", not(linked.get(g)), p.whenCut == "wait", answers' = answers.union(Set(answerOf(g, "wait"))),
    stage' = stage, seq' = seq, linked' = linked, keepStores, passed' = passed,
  }
  action writeMedium(g: str): bool = all {
    stage.get(g) == "toMedium", medium' = medium.setBy(g, s => s.union(Set(current(g)))), stage' = stage.set(g, "toDevice"),
    center' = center, device' = device, seq' = seq, linked' = linked, passed' = passed, answers' = answers,
  }
  action writeDevice(g: str): bool = all {
    stage.get(g) == "toDevice", device' = device.setBy(g, s => s.union(Set(current(g)))), stage' = stage.set(g, "shown"),
    center' = center, medium' = medium, seq' = seq, linked' = linked, passed' = passed, answers' = answers,
  }
  action pass(g: str): bool = all {
    stage.get(g) == "shown", passed' = passed.setBy(current(g), n => n + 1), stage' = stage.set(g, "none"),
    seq' = seq, linked' = linked, keepStores, answers' = answers,
  }
  // 端末が壊れ、予備の端末に替わる。媒体があれば、その記録を引き継ぐ。まだ通していない一件は、同じ番号で続ける。
  // 引き継ぐ途中で起きる失敗は「端末と媒体の故障.qnt」で調べる。
  action replaceDevice(g: str): bool = all {
    device' = device.set(g, medium.get(g)), center' = center, medium' = medium,
    stage' = stage.set(g, if (stage.get(g) == "none") "none" else if (medium.get(g).contains(current(g))) "shown" else "read"),
    seq' = seq, linked' = linked, passed' = passed, answers' = answers,
  }
  // 端末で判定するパターンでも、本部との通信は切れたりつながったりする。
  action changeLink(g: str): bool = all {
    linked' = linked.setBy(g, b => not(b)), seq' = seq, stage' = stage, keepStores, passed' = passed, answers' = answers,
  }
  // 切れている間に端末へ残した記録を、つながった時に相手へ渡す。
  action send(p: Pattern, g: str): bool = all {
    p.center != "none", linked.get(g), center' = center.union(device.get(g)), device' = device, medium' = medium,
    seq' = seq, stage' = stage, linked' = linked, passed' = passed, answers' = answers,
  }
  // 相手の機器が壊れる。確定した記録が残らなければ、空の機器に替わる。
  action replaceCenter(p: Pattern): bool = all {
    p.center != "none", center' = if (p.centerDurable) center else Set(), device' = device, medium' = medium,
    seq' = seq, stage' = stage, linked' = linked, passed' = passed, answers' = answers,
  }
  action stutter = all { linked' = linked, keepStores, seq' = seq, stage' = stage, passed' = passed, answers' = answers }

  action stepOf(p: Pattern): bool = {
    nondet g = GATES.oneOf()
    any {
      read(g), judgeHere(p, g), judgeAtCenter(p, g, false), judgeAtCenter(p, g, true), wait(p, g), writeMedium(g), writeDevice(g), pass(g),
      replaceDevice(g), changeLink(g), send(p, g), replaceCenter(p), stutter,
    }
  }
  action stepTerminal = stepOf(TERMINAL)
  action stepHq = stepOf(HQ)
  action stepVenue = stepOf(VENUE)
  // サーバーが記録を失わない場合。通信が切れることだけで違反が起きるかを見る
  action stepVenueKept = stepOf({ ...VENUE, centerDurable: true })
  action stepVenueKeptCopied = stepOf({ ...VENUE_COPIED, centerDurable: true })
  action stepVenueCopied = stepOf(VENUE_COPIED)
  action stepVenueChecked = stepOf(VENUE_CHECKED)
  action stepVenueOwn = stepOf(VENUE_OWN)
  // 頼った保証を外したもの
  action stepTerminalNoCopy = stepOf({ ...TERMINAL, copies: false })
  action stepHqNotDurable = stepOf({ ...HQ, centerDurable: false })
  action stepVenueOwnNoCopy = stepOf({ ...VENUE_OWN, copies: false })
  action step = stepTerminal

  // どのパターンにも当てる条件
  def entered(g: str): int = passed.get({ gate: g, seq: 1 }) + passed.get({ gate: g, seq: 2 })
  val neverMoreThanListed = GATES.forall(g => entered(g) <= 1)
  val everyEntryKept = ENTRIES.forall(e => passed.get(e) > 0 implies center.union(device.get(e.gate)).union(medium.get(e.gate)).contains(e))
  val sameAnswerWhenCut = answers.forall(a => answers.forall(b =>
    a.here == b.here and a.elsewhere == b.elsewhere and a.linked != b.linked implies a.says == b.says))
  // 条件ではなく、パターンの違いを見るための性質
  val neverUsedAtBothGates = not(entered("down") > 0 and entered("up") > 0)

  // 前件に届く例
  action admitHere(p: Pattern, g: str): bool = read(g).then(judgeHere(p, g)).then(writeMedium(g)).then(writeDevice(g)).then(pass(g))
  action admitAtCenter(p: Pattern, g: str): bool = read(g).then(judgeAtCenter(p, g, false)).then(pass(g))
  // 端末方式：同じ入口の二度目は断り、本部との通信が切れても、もう一つの入口で入れる。後で取り込むと二件になる。
  run terminalDayTest =
    init.then(admitHere(TERMINAL, "down")).then(read("down")).then(judgeHere(TERMINAL, "down")).expect(entered("down") == 1 and stage.get("down") == "none")
      .then(changeLink("up")).then(admitHere(TERMINAL, "up")).expect(not(neverUsedAtBothGates) and everyEntryKept)
  // 端末方式：媒体に書いた後に端末が壊れ、予備の端末が同じ番号で続ける。
  run terminalReplacedTest =
    init.then(read("down")).then(judgeHere(TERMINAL, "down")).then(writeMedium("down")).then(replaceDevice("down")).then(pass("down"))
      .then(read("down")).then(judgeHere(TERMINAL, "down")).expect(entered("down") == 1 and stage.get("down") == "none")
  // 本部方式：応答が失われても同じ番号で尋ね直して入る。もう一つの入口では断られる。
  run hqDayTest =
    init.then(read("down")).then(judgeAtCenter(HQ, "down", true)).then(replaceDevice("down")).then(judgeAtCenter(HQ, "down", false)).then(pass("down"))
      .then(read("up")).then(judgeAtCenter(HQ, "up", false)).expect(entered("down") == 1 and stage.get("up") == "none")
  // 本部方式：通信が切れると、残りのある人が待つ。
  run hqCutTest = init.then(read("down")).then(changeLink("down")).then(judgeAtCenter(HQ, "down", false)).fail()
  // 会場内サーバー方式：つながっていれば、もう一つの入口で断れる。
  run venueLinkedTest = init.then(admitAtCenter(VENUE, "down")).then(read("up")).then(judgeAtCenter(VENUE, "up", false)).expect(stage.get("up") == "none")
  // 会場内サーバー方式：通信が切れている間も入り、つながった後に記録を渡す。
  run venueCutTest =
    init.then(changeLink("up")).then(admitHere(VENUE_OWN, "up")).then(changeLink("up")).then(send(VENUE_OWN, "up"))
      .expect(center == Set({ gate: "up", seq: 1 }) and entered("up") == 1)
}
