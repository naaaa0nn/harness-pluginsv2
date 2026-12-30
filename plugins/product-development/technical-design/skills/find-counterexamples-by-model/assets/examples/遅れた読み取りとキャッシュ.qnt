// 確かめること：DB の更新もキャッシュの削除も終わった後に、古い値がキャッシュに残らないか。
// 設計が足した守りを off に入れて外し、どれが何に効いているかを見る。
// 構成は仮の例。一つのキーを cache-aside で読み、値の代わりに DB の更新回数を持つ。
// 未検証の範囲：有効期限、キャッシュの喪失、二つの更新が重なる時。
// 喪失で世代番号も消えると、遅れた読み取りが古い値を書き戻しうる。
module cacheAside {
  type Guard =
    | DeleteBefore   // DB を更新する前にも、キャッシュを消す
    | DeleteAfter    // DB を更新した後に、キャッシュを消す
    | KeepDelete     // 消す仕事を DB の更新と一緒に残し、クラッシュしても再開する
    | CheckGeneration // 読み始めた後にキャッシュが消されていたら、書き込みを断る
  type Reader = Idle | Started(int) | Loaded({ gen: int, value: int })
  type Writer = Resting | Cleared | Committed
  pure val guards = Set(DeleteBefore, DeleteAfter, KeepDelete, CheckGeneration)
  pure val readers = Set(1, 2)
  pure val maxWrites = 2

  var off: Set[Guard]
  var db: int
  var cache: int         // -1 は、値が無い
  var generation: int    // キャッシュを消した回数
  var writer: Writer
  var reading: int -> Reader

  // 守りの外し方 16 通りの、どれからでも始まる。外さないのは Set() である。
  action init = {
    nondet removed = guards.powerset().oneOf()
    all {
      off' = removed, db' = 0, cache' = -1, generation' = 0, writer' = Resting,
      reading' = readers.mapBy(_ => Idle),
    }
  }
  action clear = all { cache' = -1, generation' = generation + 1 }
  action keepCache = all { cache' = cache, generation' = generation }

  action beginWrite = all {
    writer == Resting, db < maxWrites, writer' = Cleared,
    if (DeleteBefore.in(off)) keepCache else clear,
    off' = off, db' = db, reading' = reading,
  }
  action commit = all {
    writer == Cleared, db' = db + 1,
    writer' = if (DeleteAfter.in(off)) Resting else Committed,
    keepCache, off' = off, reading' = reading,
  }
  action deleteAfter = all {
    writer == Committed, clear, writer' = Resting, off' = off, db' = db, reading' = reading,
  }
  // 確定した後に落ちる。消す仕事が残っていなければ、だれも消さない。
  action crash = all {
    writer == Committed, writer' = if (KeepDelete.in(off)) Resting else Committed,
    keepCache, off' = off, db' = db, reading' = reading,
  }
  action miss(r: int): bool = all {
    reading.get(r) == Idle, cache == -1, reading' = reading.set(r, Started(generation)),
    keepCache, off' = off, db' = db, writer' = writer,
  }
  action load(r: int): bool = match reading.get(r) {
    | Started(g) => all {
        reading' = reading.set(r, Loaded({ gen: g, value: db })),
        keepCache, off' = off, db' = db, writer' = writer,
      }
    | _ => all { false, stutter }
  }
  action fill(r: int): bool = match reading.get(r) {
    | Loaded(x) => all {
        cache' = if (CheckGeneration.in(off) or x.gen == generation) x.value else cache,
        generation' = generation, reading' = reading.set(r, Idle),
        off' = off, db' = db, writer' = writer,
      }
    | _ => all { false, stutter }
  }
  action stutter = all { keepCache, off' = off, db' = db, writer' = writer, reading' = reading }
  action step = {
    nondet r = readers.oneOf()
    any { beginWrite, commit, deleteAfter, crash, miss(r), load(r), fill(r), stutter }
  }

  // 更新も削除も終わっていれば、キャッシュは空か、今の値である
  val noStaleLeft = writer == Resting implies (cache == -1 or cache == db)

  pure def without(removed: Set[Guard], now: Set[Guard], ok: bool): bool = now == removed implies ok

  // 守りを一つも外さない設計と、守りを一つ外した変異
  val asDesigned = without(Set(), off, noStaleLeft)
  val offDeleteBefore = without(Set(DeleteBefore), off, noStaleLeft)
  val offDeleteAfter = without(Set(DeleteAfter), off, noStaleLeft)
  val offKeepDelete = without(Set(KeepDelete), off, noStaleLeft)
  val offCheckGeneration = without(Set(CheckGeneration), off, noStaleLeft)
  // 赤くなる三つを外さない限り、DeleteBefore があってもなくても、古い値は残らない
  val onlyThreeMatter =
    off.intersect(Set(DeleteAfter, KeepDelete, CheckGeneration)) == Set() implies noStaleLeft

  // 空虚な合格でない：更新の後に、今の値がキャッシュに載る
  action designed = all {
    off' = Set(), db' = 0, cache' = -1, generation' = 0, writer' = Resting,
    reading' = readers.mapBy(_ => Idle),
  }
  run freshAfterWriteTest = designed.then(beginWrite).then(commit).then(crash).then(deleteAfter)
    .then(miss(1)).then(load(1)).then(fill(1)).expect(db == 1 and cache == 1 and writer == Resting)
  // 遅れた読み取りの書き込みを、世代の確認が断る
  run lateFillRefusedTest = designed.then(miss(1)).then(load(1)).then(beginWrite).then(commit).then(deleteAfter)
    .then(fill(1)).expect(db == 1 and cache == -1 and reading.get(1) == Idle)
}
