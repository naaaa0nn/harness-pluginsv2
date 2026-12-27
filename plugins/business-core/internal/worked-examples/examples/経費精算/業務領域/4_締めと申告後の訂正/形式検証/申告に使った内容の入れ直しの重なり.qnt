// 申告に使った内容を入れ直す間に、別の入れ直しや、遅れた送り直しが重なっても、効いている内容を取り違えないか。
// 確かめる決まり：業務知識「申告に使った内容を記録する」、永続化「申告に使った内容は、見ていた内容の次に残る」
//
// 捨てたもの：日付、槙野が書く言葉、どの締めた内容から写したか。内容は、行ごとの金額だけで表す。
//
//   quint verify "申告に使った内容の入れ直しの重なり.qnt" --backend=tlc --invariants overWhatWasSeen oldStays allRows sameIsAnswered
//   quint test "申告に使った内容の入れ直しの重なり.qnt"
module filed_again {
  // どの決まりを当てるか。すべて真の ALL が、業務知識の決まりである。
  //   comparesSeen 見ていたいちばん後の記録が、確定する時もいちばん後なら足す
  //   sameIsOne    いちばん後の記録と同じ内容なら、足さずに、その番号を返す
  //   keepsOld     前の記録を書き換えず、次の番号で足す
  //   wholeAtOnce  記録と、その行のすべてを、一緒に確定する
  type Rule = { comparesSeen: bool, sameIsOne: bool, keepsOld: bool, wholeAtOnce: bool }
  pure val ALL: Rule = { comparesSeen: true, sameIsOne: true, keepsOld: true, wholeAtOnce: true }

  // 行は小道具と家賃の二つ。金額はそれぞれ二通り。0 は、行がまだ無い。
  type Rows = { prop: int, rent: int }
  // seen は、入れ始めた時に見ていた、いちばん後の記録の番号。0 は、まだ一つも無い。
  type Input = { seen: int, rows: Rows }
  pure val MOST: int = 4            // 入れる回数の、探索の上限。業務の上限ではない

  var records: int -> { rows: Rows, seen: int }   // 番号ごとの、申告に使った内容
  var sent: Set[Input]                            // 送った入力。応答が届かなければ、いつでも、何度でも、もう一度届く
  var told: Set[(int, Rows)]                      // 槙野に「この番号で残した」と返した、番号と内容（検査のためだけに持つ）
  var refusedSame: bool                           // もう効いている内容の入力を、拒んだ（検査のためだけに持つ）

  pure def last(r: int -> { rows: Rows, seen: int }): int = r.keys().size()
  action init = all { records' = Map(), sent' = Set(), told' = Set(), refusedSame' = false }
  // 槙野が、いちばん後の記録を見て、内容を入れて送る。
  action send(p: int, h: int): bool = all {
    sent.size() < MOST, sent' = sent.union(Set({ seen: last(records), rows: { prop: p, rent: h } })),
    records' = records, told' = told, refusedSame' = refusedSame,
  }
  // 送った入力が届き、確定する。
  action arrive(r: Rule, x: Input): bool = {
    val n = last(records)
    val same = n > 0 and records.get(n).rows == x.rows
    val fresh = r.comparesSeen implies x.seen == n
    val no = if (r.keepsOld or n == 0) n + 1 else n
    val rows = if (r.wholeAtOnce) x.rows else { ...x.rows, rent: 0 }
    all {
      n < MOST + 1,
      if (same and r.sameIsOne) all { records' = records, told' = told.union(Set((n, x.rows))), refusedSame' = refusedSame }
      else if (fresh) all { records' = records.put(no, { rows: rows, seen: x.seen }), told' = told.union(Set((no, x.rows))), refusedSame' = refusedSame }
      else all { records' = records, told' = told, refusedSame' = (refusedSame or same) },
      sent' = sent,
    }
  }
  action stutter = all { records' = records, sent' = sent, told' = told, refusedSame' = refusedSame }
  action stepBy(r: Rule): bool = any {
    { nondet p = Set(1, 2).oneOf() nondet h = Set(1, 2).oneOf() send(p, h) },
    { nondet x = sent.oneOf() arrive(r, x) }, stutter,
  }
  action step = stepBy(ALL)

  // どの記録も、槙野が、その一つ前の記録を見て入れたものである。古い送り直しが、新しい内容を戻さない。
  val overWhatWasSeen = records.keys().forall(n => records.get(n).seen == n - 1)
  // 「残した」と返した内容は、その番号のまま、後から変わらない。
  val oldStays = told.forall(t => records.keys().contains(t._1) and records.get(t._1).rows == t._2)
  // どの記録にも、すべての行がある。
  val allRows = records.keys().forall(n => records.get(n).rows.prop > 0 and records.get(n).rows.rent > 0)
  // いま効いている内容をもう一度送っても、拒まずに、先の番号を返す。
  val sameIsAnswered = not(refusedSame)

  pure val A: Rows = { prop: 1, rent: 1 }
  pure val B: Rows = { prop: 1, rent: 2 }
  // 申告し、家賃を直して申告し直す。前の内容も残る。
  run ordinaryTest = init.then(send(1, 1)).then(arrive(ALL, { seen: 0, rows: A })).then(send(1, 2)).then(arrive(ALL, { seen: 1, rows: B }))
    .expect(last(records) == 2 and records.get(1).rows == A and records.get(2).rows == B)
  // 入れ直した後に、前の入力がもう一度届く。家賃は戻らない。
  run lateAgainTest = init.then(send(1, 1)).then(arrive(ALL, { seen: 0, rows: A })).then(send(1, 2)).then(arrive(ALL, { seen: 1, rows: B }))
    .then(arrive(ALL, { seen: 0, rows: A })).expect(last(records) == 2 and records.get(2).rows == B)
  // 二つの画面から、違う内容を入れる。後の方は受けず、見直して入れ直せる。
  run twoScreensTest = init.then(send(1, 1)).then(send(1, 2)).then(arrive(ALL, { seen: 0, rows: A })).then(arrive(ALL, { seen: 0, rows: B })).expect(last(records) == 1)
    .then(send(1, 2)).then(arrive(ALL, { seen: 1, rows: B })).expect(records.get(2).rows == B)
  // 同じ入力が続けて二度届く。記録は一つである。
  run twiceTest = init.then(send(1, 1)).then(arrive(ALL, { seen: 0, rows: A })).then(arrive(ALL, { seen: 0, rows: A })).expect(last(records) == 1 and not(refusedSame))
  // 誤って入れ直した後、前と同じ内容に戻す。
  run backTest = init.then(send(1, 1)).then(arrive(ALL, { seen: 0, rows: A })).then(send(1, 2)).then(arrive(ALL, { seen: 1, rows: B }))
    .then(send(1, 1)).then(arrive(ALL, { seen: 2, rows: A })).expect(last(records) == 3 and records.get(3).rows == A)
}
