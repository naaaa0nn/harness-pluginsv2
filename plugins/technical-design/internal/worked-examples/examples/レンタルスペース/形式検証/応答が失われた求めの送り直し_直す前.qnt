// 同じ求めがもう一度届いて重なるとき、条件を一つずつ外すと何が起きるか。
// 設計の参照先 [部屋をロックして空きを確かめる](../機能/予約の受付と成立.md#部屋をロックして空きを確かめる)
// 性質、前提、捨てたものは「応答が失われた求めの送り直し.qnt」と同じである。stepAsAgreed は今の決まりのままで、ほかは条件を一つずつ外した形である。
module resent_request_before {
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
  action step = stepAsAgreed
  action stepAsAgreed = {
    nondet p = BOTH.oneOf()
    nondet c = 0.to(2).oneOf()
    any { read(p, c), commit(p), toggleRoom }
  }

  val oneRecord = records.length() <= 1
  val sameAnswer = answers.forall(a => answers.forall(b => a.content == b.content implies a.result == b.result))
  val otherContentRefused = records.length() > 0 and records[0].content != 0 implies answers.forall(a => a.content != records[0].content implies a.result == "otherContent")

  action allOf(commitOf: int => bool): bool = {
    nondet p = BOTH.oneOf()
    nondet c = 0.to(2).oneOf()
    any { read(p, c), commitOf(p), toggleRoom }
  }
  // 冪等キーの一意の制約を置かず、読んだ時に結果が無ければ残す。
  action stepNoUnique = allOf(p => commitWith(p, works.get(p).found and records.length() > 0, true, true))
  // 中身が違っても、初めの結果を返す。
  action stepIgnoreContent = allOf(p => commitWith(p, records.length() > 0, false, true))
  // 断った結果を残さない。
  action stepForgetRefusal = allOf(p => commitWith(p, records.length() > 0, true, false))
  // 「受け付けなかった」と残す処理だけが、読んだ時に結果が無ければ残す。
  action stepMarkAsRead = allOf(p => commitWith(p, records.length() > 0 and (works.get(p).content != 0 or works.get(p).found), true, true))
}
