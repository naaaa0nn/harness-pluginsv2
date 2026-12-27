// 振込を頼む処理が止まったとみなされ、別の処理が引き継いだ後、前の処理が動き出しても、二度入金しないか。
// 設計の参照先 [結果を確かめてから次の振込を頼む](../機能/貸す人への支払い.md#結果を確かめてから次の振込を頼む)
// 確かめる決まりと、性質の名前：
//   題材の説明 振込の頼み直し、壊れ方の 振込結果が不明  paidOnce「一枚の支払明細で、戻っていない振込は高々一件である」
//
// 銀行は、同じ回の頼みが二度届けば、二度とも受け付けうる。締め切りを過ぎた頼みは断る（銀行の結果確認と締め切り）。
// いつ頼み直してよいかは、業務の決まりとして受け取る。調べるのは、設計が足した引き継ぎだけである。
// 捨てたもの：金額と口座。締め切りは、回ごとに、過ぎたかどうかだけで表した。
//
//   quint verify "振込の頼み直し.qnt" --backend=tlc --invariants paidOnce
//   quint test "振込の頼み直し.qnt"
module payout_takeover {
  type Plan = { takeOverSends: bool }
  pure val CHOSEN: Plan = { takeOverSends: false }
  // holders：まだ送っていない処理の数。accepted：銀行が受け付けた回数。closed：振込日の締め切りを過ぎた。known は、waiting、returned、notAccepted
  type Try = { holders: int, accepted: int, returned: int, closed: bool, known: str }
  var tries: List[Try]

  action init = tries' = List()
  action replaceTry(i: int, t: Try): bool = tries' = tries.replaceAt(i, t)
  // 何回目かと振込日を残す。前の回が受け付けられていないか、戻ったと決まるまで、次の回を残さない。
  action record = all {
    tries.length() < 3, if (tries.length() == 0) true else tries[tries.length() - 1].known != "waiting",
    tries' = tries.append({ holders: 1, accepted: 0, returned: 0, closed: false, known: "waiting" }),
  }
  // 残した後に止まった処理が、いつ動き出して送ってもよい。締め切りを過ぎた頼みは、銀行が断る。
  action send(i: int): bool = all {
    tries[i].holders > 0, replaceTry(i, { ...tries[i], holders: tries[i].holders - 1, accepted: tries[i].accepted + (if (tries[i].closed) 0 else 1) }),
  }
  // 止まったとみなした処理から、別の処理が引き継ぐ。選んだ設計では、送らずに尋ねるので、送る処理は増えない。
  action takeOver(p: Plan, i: int): bool = all {
    tries[i].known == "waiting", tries[i].holders + tries[i].accepted < 2,
    replaceTry(i, { ...tries[i], holders: tries[i].holders + (if (p.takeOverSends) 1 else 0) }),
  }
  action close(i: int): bool = all { not(tries[i].closed), replaceTry(i, { ...tries[i], closed: true }) }
  action bounce(i: int): bool = all { tries[i].returned < tries[i].accepted, replaceTry(i, { ...tries[i], returned: tries[i].accepted }) }
  // 戻ったという知らせか、締め切りの後に尋ねた答えを受け取る。
  action learn(i: int): bool = all {
    tries[i].known == "waiting", tries[i].returned > 0 or (tries[i].closed and tries[i].accepted == 0),
    replaceTry(i, { ...tries[i], known: if (tries[i].returned > 0) "returned" else "notAccepted" }),
  }
  action stutter = tries' = tries
  action stepOf(p: Plan): bool = any {
    record, stutter,
    all { tries.length() > 0, { nondet i = tries.indices().oneOf() any { send(i), takeOver(p, i), close(i), bounce(i), learn(i) } } },
  }
  action step = stepOf(CHOSEN)

  val paidOnce = tries.foldl(0, (n, t) => n + t.accepted - t.returned) <= 1

  // 前件に届く例
  // 引き継いだ処理は、尋ねて、受け付けられていると知る。前の処理が送った一件だけが残る。
  run takenOverTest = init.then(record).then(takeOver(CHOSEN, 0)).then(send(0)).expect(tries[0].accepted == 1 and tries[0].holders == 0)
  // 送る前に止まった処理が、2回目を頼んだ後に動き出す。
  run lateSendTest = init.then(record).then(close(0)).then(learn(0)).then(record).then(send(1)).then(send(0)).expect(tries[0].accepted == 0 and tries[1].accepted == 1)
  run bouncedTest = init.then(record).then(send(0)).then(bounce(0)).then(learn(0)).then(record).then(send(1)).expect(tries.length() == 2 and paidOnce)
  run askedTooEarlyTest = init.then(record).then(learn(0)).fail()
}
