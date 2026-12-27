// 応答が失われて送り直しても、写真を保管した後に止まっても、記録は一件で、答えと食い違わないか。
// 性質と、もとになる決まり：
//   recordedOnce    [同じ操作の送り直し](../題材の説明.md#立替)、[応答の消失と送り直し](../全体.md#一つずつ確定する)。同じ番号の操作は、一度だけ成立する
//   replyIsTrue     [記録を失わない構成](../全体.md#構成)、[応答の消失と送り直し](../全体.md#一つずつ確定する)。「記録した」と答えた操作は、記録がある。「拒んだ」と答えた操作は、記録が無い
//   recordHasPhoto  [写真の保管後の中断](../機能/支払いの記録.md#領収書の写真を先に保管する)。記録が指す写真は、保管してある
//   samePhotoOnce   [写真の保管後の中断](../機能/支払いの記録.md#領収書の写真を先に保管する)。同じ写真は、一つだけ保管する
//
// 画面は、番号を一つ決めて送り、答えが来るまで同じ番号で送り直す。要求は二つまで重なり、応答は失われうる。
// サーバーは、写真を保管する、読む、確定する、の順に進み、どこでも止まる。確定の条件は、途中で満たせなくなることがある。
// 捨てたもの：操作の控えと復元（[復元と再開](../形式検証/検証の記録.md#データベースを過去の時点へ戻した後に再開する)で調べる）、写真の中身が違う場合。
//
//   quint verify "操作の送り直しと写真の保管.qnt" --backend=tlc --invariants recordedOnce replyIsTrue recordHasPhoto samePhotoOnce → 違反なし
//   quint test "操作の送り直しと写真の保管.qnt" → 重なりが起きる例
module resend_and_photo {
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

  action step = stepBy(ALL)
  val recordedOnce = records <= 1
  val replyIsTrue = and { shown == "記録した" implies records == 1, shown == "拒んだ" implies records == 0 }
  val recordHasPhoto = records > 0 implies photos > 0
  val samePhotoOnce = photos <= 1

  // 確定した後、応答が失われる。送り直せば、初回の結果が返る。
  run replyLostTest = init.then(send(1)).then(keepPhoto(ALL, 1)).then(read(ALL, 1)).then(commit(ALL, 1)).then(stop(1)).then(send(2)).then(keepPhoto(ALL, 2)).then(read(ALL, 2)).then(commit(ALL, 2)).then(reply(ALL, 2))
    .expect(records == 1 and shown == "記録した" and photos == 1)
  // 写真を保管した後に止まる。送り直せば記録される。
  run stoppedAfterPhotoTest = init.then(send(1)).then(keepPhoto(ALL, 1)).then(stop(1)).expect(records == 0 and photos == 1)
  // 拒んだ後に条件が戻っても、同じ番号では、拒んだ結果を返す。
  run refusedStaysTest = init.then(change).then(send(1)).then(send(2)).then(keepPhoto(ALL, 1)).then(read(ALL, 1)).then(commit(ALL, 1)).then(change).then(keepPhoto(ALL, 2)).then(read(ALL, 2)).then(commit(ALL, 2)).then(reply(ALL, 2))
    .expect(records == 0 and shown == "拒んだ")
}
