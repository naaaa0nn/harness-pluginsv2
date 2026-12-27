// 応答が失われて送り直しても、写真を保管した後に止まっても、記録は一件で、答えと食い違わないか。条件を一つずつ外すと、何が起きるか。
// 決まりどおりの形は「操作の送り直しと写真の保管.qnt」にある。
//
//   quint verify "操作の送り直しと写真の保管_直す前.qnt" --backend=tlc --step=stepNoKey --invariants recordedOnce
//     → 違反。応答が失われ、同じ番号で送り直した。二件記録した。
//   quint verify "操作の送り直しと写真の保管_直す前.qnt" --backend=tlc --step=stepForgetsRefusal --invariants replyIsTrue
//     → 違反。送り直した要求が重なり、先の一つを「拒んだ」と答えた後に、条件が戻って、もう一つを記録した。
//   quint verify "操作の送り直しと写真の保管_直す前.qnt" --backend=tlc --step=stepRecordFirst --invariants recordHasPhoto
//     → 違反。記録した後、写真を保管する前に止まった。
//   quint verify "操作の送り直しと写真の保管_直す前.qnt" --backend=tlc --step=stepNewName --invariants samePhotoOnce
//     → 違反。送り直すたびに、同じ写真が増えた。
module resend_and_photo_before {
  // どの仕組みを当てるか。
  //   uniqueKey     冪等キーを一意にし、確定する時に、もうあれば初回の結果を返す
  //   keepsRefusal  拒んだ結果も、同じ番号で残す
  //   photoFirst    写真を保管してから、記録する
  //   namedByContent 写真の名前を、事業者と内容から決める
  type Design = { uniqueKey: bool, keepsRefusal: bool, photoFirst: bool, namedByContent: bool }
  pure val ALL: Design = { uniqueKey: true, keepsRefusal: true, photoFirst: true, namedByContent: true }
  pure val REQS: Set[int] = 1.to(3)
  // step  まだ | 届いた | 保管した | 読んだ | 確定した | 止まった。known は、読んだ時に、同じ番号の結果があったか
  type Req = { step: str, known: str, result: str }
  var reqs: int -> Req
  var records: int              // 確定した記録の数
  var stored: str               // 番号と一緒に残した結果。"" は無い
  var photos: int               // 保管した写真の数
  var allowed: bool             // いま、確定の条件を満たすか
  var shown: str                // 画面が受け取った答え。"" は、まだ分からない
  var changed: int              // 条件が変わった回数（探索の上限のためだけに持つ）

  action init = all {
    reqs' = REQS.mapBy(_ => { step: "まだ", known: "", result: "" }), records' = 0, stored' = "", photos' = 0, allowed' = true, shown' = "", changed' = 0,
  }
  action hold = all { records' = records, stored' = stored, photos' = photos, allowed' = allowed, shown' = shown, changed' = changed }
  // 答えが分からない間だけ、同じ番号で送る。
  action send(q: int): bool = all {
    shown == "", reqs.get(q).step == "まだ", reqs' = reqs.set(q, { step: "届いた", known: "", result: "" }), hold,
  }
  action keepPhoto(d: Design, q: int): bool = all {
    reqs.get(q).step == (if (d.photoFirst) "届いた" else "確定した"), d.photoFirst or reqs.get(q).result == "記録した",
    photos' = if (d.namedByContent and photos > 0) photos else photos + 1,
    reqs' = reqs.set(q, { ...reqs.get(q), step: if (d.photoFirst) "保管した" else "答えられる" }),
    records' = records, stored' = stored, allowed' = allowed, shown' = shown, changed' = changed,
  }
  action read(d: Design, q: int): bool = all {
    reqs.get(q).step == (if (d.photoFirst) "保管した" else "届いた"), reqs' = reqs.set(q, { step: "読んだ", known: stored, result: "" }), hold,
  }
  action commit(d: Design, q: int): bool = {
    val before = if (d.uniqueKey) stored else ""
    val result = if (before != "") before else if (allowed) "記録した" else "拒んだ"
    val adds = before == "" and result == "記録した"
    all {
      reqs.get(q).step == "読んだ", reqs' = reqs.set(q, { ...reqs.get(q), step: "確定した", result: result }),
      records' = if (adds) records + 1 else records, stored' = if (before == "" and (adds or d.keepsRefusal)) result else stored,
      photos' = photos, allowed' = allowed, shown' = shown, changed' = changed,
    }
  }
  // 応答が届く。止まれば、応答は届かない。
  action reply(d: Design, q: int): bool = all {
    reqs.get(q).step == (if (d.photoFirst or reqs.get(q).result == "拒んだ") "確定した" else "答えられる"),
    shown' = if (shown == "") reqs.get(q).result else shown, reqs' = reqs.set(q, { ...reqs.get(q), step: "止まった" }),
    records' = records, stored' = stored, photos' = photos, allowed' = allowed, changed' = changed,
  }
  action stop(q: int): bool = all { reqs.get(q).step != "まだ", reqs.get(q).step != "止まった", reqs' = reqs.set(q, { ...reqs.get(q), step: "止まった" }), hold }
  action change = all { changed < 2, allowed' = not(allowed), changed' = changed + 1, reqs' = reqs, records' = records, stored' = stored, photos' = photos, shown' = shown }
  action stutter = all { reqs' = reqs, hold }
  action stepBy(d: Design): bool = {
    nondet q = REQS.oneOf()
    any { send(q), keepPhoto(d, q), read(d, q), commit(d, q), reply(d, q), stop(q), change, stutter }
  }

  // 同じ番号の操作も、新しい操作として確定する。
  action stepNoKey = stepBy({ ...ALL, uniqueKey: false })
  // 拒んだ結果は残さない。
  action stepForgetsRefusal = stepBy({ ...ALL, keepsRefusal: false })
  // 記録してから、写真を保管する。
  action stepRecordFirst = stepBy({ ...ALL, photoFirst: false })
  // 送るたびに、写真に新しい名前を付ける。
  action stepNewName = stepBy({ ...ALL, namedByContent: false })
  action step = stepNoKey
  val recordedOnce = records <= 1
  val replyIsTrue = and { shown == "記録した" implies records == 1, shown == "拒んだ" implies records == 0 }
  val recordHasPhoto = records > 0 implies photos > 0
  val samePhotoOnce = photos <= 1
}
