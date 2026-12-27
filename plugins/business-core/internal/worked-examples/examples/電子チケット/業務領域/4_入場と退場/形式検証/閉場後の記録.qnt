// 閉場した後、入口の端末を無くしても、入場の記録が一件も失われないか。
// 決まり：入場と退場の業務知識の「保証」、永続化の「残す事実と時点」。
//
// 入口の端末から窓口の端末へ記録を写し、件数が同じになった時に、写し終えたとする。その後に、二つの端末は会場を離れる。
// どちらからでも、入場の集計が受け取れる。受領確認を得た端末から消す。
// 写さないもの：入口がいくつあるか。入口ごとに、同じことを別々に行う。記録の中身。写し間違いは、件数と番号で見つけて写し直す。
// 無くすのは、会場を離れてから本部に着くまでの間で、二つの端末のうち一つまでとする。
//   nothingLost        閉場までに入れた入場は、どれも、入口の端末、窓口の端末、集計のどこかに残る
//   clearedOnlyReceived 端末から消した入場は、集計が受け取っている
module after_closing {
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
  // 写し終えたと示してから、それぞれが会場を離れる。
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
  action step = any { copy, carryGate, carryWindow, arriveGate, arriveWindow, loseGate, loseWindow, receive(gate), receive(window), clearGate, clearWindow, stutter }

  val nothingLost = ENTRIES.subseteq(gate.records.union(window.records).union(received))
  val clearedOnlyReceived = cleared.subseteq(received)

  // 正常に終わった例：写してから運び、入口の端末から受け取って、両方から消す。
  run carriedTest =
    init.then(copyAll).then(carryGate).then(arriveGate).then(takeAll(gate)).expect(received == ENTRIES)
  // 場面に届いた例：入口の端末を無くしても、窓口の端末から受け取れる。
  run gateLostTest =
    init.then(copyAll).then(carryGate).then(carryWindow).then(loseGate).then(arriveWindow).then(takeAll(window)).expect(received == ENTRIES and gate.place == "lost")
  // 場面に届いた例：一件しか写せていなければ、まだ運べない。
  run notCopiedTest = init.then(copyOne(1)).then(carryGate).fail()
  action copyOne(e: int): bool = all { window' = { ...window, records: window.records.union(Set(e)) }, gate' = gate, keepRest }
  action copyAll = all { window' = { ...window, records: ENTRIES }, gate' = gate, keepRest }
  action takeAll(d: Device): bool = all { d.place == "office", received' = received.union(d.records), gate' = gate, window' = window, cleared' = cleared }
}
