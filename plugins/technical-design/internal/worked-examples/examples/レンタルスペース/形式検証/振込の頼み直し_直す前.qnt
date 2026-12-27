// 振込を別の処理が引き継ぐとき、条件を外すと何が起きるか。
// 設計の参照先 [結果を確かめてから次の振込を頼む](../機能/貸す人への支払い.md#結果を確かめてから次の振込を頼む)
// 性質、前提、捨てたものは「振込の頼み直し.qnt」と同じである。stepAsAgreed は今の手順のままである。
module payout_takeover_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = stepOf(CHOSEN)

  val paidOnce = tries.foldl(0, (n, t) => n + t.accepted - t.returned) <= 1

  // 引き継いだ処理が、尋ねずに同じ回を送る。
  action stepTakeOverSends = stepOf({ takeOverSends: true })
}
