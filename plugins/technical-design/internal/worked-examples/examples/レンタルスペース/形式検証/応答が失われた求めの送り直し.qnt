// 応答が失われて同じ求めがもう一度届き、「受け付けなかった」と残す処理とも重なっても、求めを一度だけ受け付け、同じ答えを返すか。
// 設計の参照先 [部屋をロックして空きを確かめる](../機能/予約の受付と成立.md#部屋をロックして空きを確かめる)
// 確かめる決まりと、性質の名前：
//   題材の説明 同じ求めの再送、壊れ方の 受付の応答の喪失                                              oneRecord、sameAnswer
//   同じ求めの再送 を守る場所「冪等キーが同じで中身が違えば断る」                            otherContentRefused
//   控えだけがあって確定しなかった求めに「受け付けなかった」と残すこと                  oneRecord、sameAnswer
//
// 一つの冪等キーで、同じ中身か、違う中身の求めが、何度でも届く。部屋は、途中で空いたり塞がったりする。
// 求めの処理も、「受け付けなかった」と残す処理も、読む一歩と確定する一歩に分け、二つまで重なる。
// 捨てたもの：代金、時間の範囲、5分という長さ。控えは、求めを処理する前に必ず書けたとした。
//
//   quint verify "応答が失われた求めの送り直し.qnt" --backend=tlc --invariants oneRecord sameAnswer otherContentRefused
//   quint test "応答が失われた求めの送り直し.qnt"
module resent_request {
  type Record = { content: int, result: str }                 // content の0は、「受け付けなかった」と残したもの
  type Work = { busy: bool, content: int, found: bool }
  pure val BOTH: Set[int] = Set(1, 2)
  pure val IDLE: Work = { busy: false, content: 0, found: false }

  var records: List[Record]        // この冪等キーで残した結果
  var answers: Set[Record]         // 画面に返した答え
  var free: bool                   // 部屋が空いている
  var works: int -> Work

  action init = all { records' = List(), answers' = Set(), free' = true, works' = BOTH.mapBy(p => IDLE) }
  action read(p: int, c: int): bool = all {
    not(works.get(p).busy), works' = works.set(p, { busy: true, content: c, found: records.length() > 0 }), records' = records, answers' = answers, free' = free,
  }
  action addRecord(p: int, result: str, kept: bool): bool = {
    val c = works.get(p).content
    all {
      records.length() < 3, records' = if (kept) records.append({ content: c, result: result }) else records,
      answers' = if (c == 0) answers else answers.union(Set({ content: c, result: result })),
    }
  }
  // found は、この冪等キーの結果が残っているか。sameOnly は、中身が違えば断るか。keepRefusal は、断った結果も残すか。
  action commitWith(p: int, found: bool, sameOnly: bool, keepRefusal: bool): bool = {
    val c = works.get(p).content
    val result = if (c == 0) "notAccepted" else if (free) "accepted" else "refused"
    all {
      works.get(p).busy, works' = works.set(p, IDLE), free' = free,
      if (found) all {
        records' = records,
        answers' = if (c == 0) answers else {
          val r = records[0]
          answers.union(Set({ content: c, result: if (sameOnly and r.content != 0 and r.content != c) "otherContent" else r.result }))
        },
      } else addRecord(p, result, keepRefusal or result != "refused"),
    }
  }
  action commit(p: int): bool = commitWith(p, records.length() > 0, true, true)
  action toggleRoom = all { free' = not(free), records' = records, answers' = answers, works' = works }
  action step = {
    nondet p = BOTH.oneOf()
    nondet c = 0.to(2).oneOf()
    any { read(p, c), commit(p), toggleRoom }
  }

  val oneRecord = records.length() <= 1
  val sameAnswer = answers.forall(a => answers.forall(b => a.content == b.content implies a.result == b.result))
  val otherContentRefused = records.length() > 0 and records[0].content != 0 implies answers.forall(a => a.content != records[0].content implies a.result == "otherContent")

  // 前件に届く例
  // 同じ求めが二つ重なる。二度目は、初めの結果を返す（受付の応答の喪失）。
  run sentTwiceTest = init.then(read(1, 1)).then(read(2, 1)).then(commit(1)).then(toggleRoom).then(commit(2)).expect(records.length() == 1 and answers.size() == 1)
  // 「受け付けなかった」と残した後に、遅れていた処理が確定しようとする。
  run markedFirstTest = init.then(read(1, 1)).then(read(2, 0)).then(commit(2)).then(commit(1)).expect(answers == Set({ content: 1, result: "notAccepted" }))
  // 断られた後に部屋が空いても、同じ求めには、断った結果を返す。
  run refusedStaysTest = init.then(toggleRoom).then(read(1, 1)).then(commit(1)).then(toggleRoom).then(read(1, 1)).then(commit(1)).expect(answers == Set({ content: 1, result: "refused" }))
  // 冪等キーが同じで、中身が違う。
  run otherContentTest = init.then(read(1, 1)).then(commit(1)).then(read(1, 2)).then(commit(1)).expect(answers.contains({ content: 2, result: "otherContent" }))
}
