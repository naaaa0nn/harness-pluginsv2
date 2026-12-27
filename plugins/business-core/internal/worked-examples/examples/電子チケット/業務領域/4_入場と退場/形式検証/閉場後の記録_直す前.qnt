// 閉場後の記録.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module after_closing_before {
  pure val ENTRIES: Set[int] = Set(1, 2, 3)      // 閉場までに入れた入場
  type Device = { records: Set[int], place: str } // place は venue（会場）、moving（運んでいる）、office（本部）、lost（無くした）

  var gate: Device          // 入口の端末
  var window: Device        // 窓口の端末
  var received: Set[int]    // 入場の集計が受け取った記録
  var cleared: Set[int]     // どちらかの端末から消した記録

  action init = all {
    gate' = { records: ENTRIES, place: "venue" }, window' = { records: Set(), place: "venue" }, received' = Set(), cleared' = Set(),
  }
  action keepRest = all { received' = received, cleared' = cleared }

  // 一件ずつ写す。途中で止まることがある。
  action copy = {
    nondet e = ENTRIES.oneOf()
    all { gate.place == "venue", window.place == "venue", gate.records.contains(e), window' = { ...window, records: window.records.union(Set(e)) }, gate' = gate, keepRest }
  }
  def copied: bool = gate.records.subseteq(window.records)
  // 全部写せたと確かめてから、それぞれを運び始める。
  action carryGate = all { gate.place == "venue", copied, gate' = { ...gate, place: "moving" }, window' = window, keepRest }
  action carryWindow = all { window.place == "venue", copied, window' = { ...window, place: "moving" }, gate' = gate, keepRest }
  action arriveGate = all { gate.place == "moving", gate' = { ...gate, place: "office" }, window' = window, keepRest }
  action arriveWindow = all { window.place == "moving", window' = { ...window, place: "office" }, gate' = gate, keepRest }
  // 運ぶ途中で、一つを無くす。
  action loseGate = all { gate.place == "moving", window.place != "lost", gate' = { records: Set(), place: "lost" }, window' = window, keepRest }
  action loseWindow = all { window.place == "moving", gate.place != "lost", window' = { records: Set(), place: "lost" }, gate' = gate, keepRest }
  // 本部に着いた端末から、記録を受け取る。両方から同じ記録が届いても、一件である。
  action receive(d: Device): bool = {
    nondet e = ENTRIES.oneOf()
    all { d.place == "office", d.records.contains(e), received' = received.union(Set(e)), gate' = gate, window' = window, cleared' = cleared }
  }
  // 受領確認を得た記録を、端末から消す。
  action clearGate = {
    nondet e = ENTRIES.oneOf()
    all { gate.records.contains(e), received.contains(e), gate' = { ...gate, records: gate.records.exclude(Set(e)) }, window' = window, received' = received, cleared' = cleared.union(Set(e)) }
  }
  action clearWindow = {
    nondet e = ENTRIES.oneOf()
    all { window.records.contains(e), received.contains(e), window' = { ...window, records: window.records.exclude(Set(e)) }, gate' = gate, received' = received, cleared' = cleared.union(Set(e)) }
  }
  action stutter = all { gate' = gate, window' = window, keepRest }
  // 今の決まりのまま。
  action stepAsAgreed = any { copy, carryGate, carryWindow, arriveGate, arriveWindow, loseGate, loseWindow, receive(gate), receive(window), clearGate, clearWindow, stutter }
  action step = stepAsAgreed

  // 全部写せたかを確かめずに運ぶ。
  action carryUnchecked = all { gate.place == "venue", gate' = { ...gate, place: "moving" }, window' = window, keepRest }
  action stepCarryUnchecked = any { copy, carryUnchecked, carryWindow, arriveGate, arriveWindow, loseGate, loseWindow, receive(gate), receive(window), clearGate, clearWindow, stutter }
  // 二つを一緒に運び、一緒に無くす。
  action loseBoth = all {
    gate.place == "moving", window.place == "moving",
    gate' = { records: Set(), place: "lost" }, window' = { records: Set(), place: "lost" }, keepRest,
  }
  action stepCarryTogether = any { copy, carryGate, carryWindow, arriveGate, arriveWindow, loseGate, loseWindow, receive(gate), receive(window), clearGate, clearWindow, stutter, loseBoth }
  // 運び始めた後、窓口の端末の写しを、受領確認を待たずに消す。
  action clearCopyEarly = {
    nondet e = ENTRIES.oneOf()
    all { gate.place != "venue", window.records.contains(e), window' = { ...window, records: window.records.exclude(Set(e)) }, gate' = gate, received' = received, cleared' = cleared.union(Set(e)) }
  }
  action stepClearCopyEarly = any { copy, carryGate, carryWindow, arriveGate, arriveWindow, loseGate, loseWindow, receive(gate), receive(window), clearGate, clearCopyEarly, stutter }
  // 前提：無くすのは、運び始めてからである。写す前に入口の端末を無くす。
  action loseBeforeCopy = all { gate.place == "venue", window.place != "lost", gate' = { records: Set(), place: "lost" }, window' = window, keepRest }
  action stepLoseBeforeCopy = any { copy, carryGate, carryWindow, arriveGate, arriveWindow, loseBeforeCopy, loseWindow, receive(gate), receive(window), clearGate, clearWindow, stutter }

  val nothingLost = ENTRIES.subseteq(gate.records.union(window.records).union(received))
  val clearedOnlyReceived = cleared.subseteq(received)
}
