// 同じ枠への同時予約。空きの読み取りと書き込みを別の一歩に分ける。
// 楽観ロックの照合列 version を照合しない step では atMostOneHolder が破れ、照合する stepSafe では破れない。
//   quint run slot.qnt --invariant=atMostOneHolder                      （違反を見つける）
//   quint run slot.qnt --step=stepSafe --invariant=atMostOneHolder      （この標本では違反なし）
//   quint run slot.qnt --step=stepSafe --observation=someoneHolds       （確定まで届く）
//   quint verify slot.qnt --step=stepSafe --invariant=atMostOneHolder --max-steps=6
module slot {
  type Client = str
  pure val CLIENTS: Set[Client] = Set("A", "B")

  var version: int                 // 枠の楽観ロックの照合列。書き込むたびに進む
  var holders: Set[Client]         // 枠を確定した利用者
  var seen: Client -> int          // 利用者が読んだ照合列 version の値（-1 は未読）
  var seenFree: Client -> bool     // 利用者が読んだ時点で空いていたか

  action init = all {
    version' = 0,
    holders' = Set(),
    seen' = CLIENTS.mapBy(_ => -1),
    seenFree' = CLIENTS.mapBy(_ => false),
  }

  // 一歩目：空きを読む
  action read(c: Client): bool = all {
    seen.get(c) == -1,
    seen' = seen.set(c, version),
    seenFree' = seenFree.set(c, holders.size() == 0),
    version' = version,
    holders' = holders,
  }

  // 二歩目：読んだ結果で書く。checkVersion が false なら version を照合しない
  action write(c: Client, checkVersion: bool): bool = all {
    seen.get(c) >= 0,
    seenFree.get(c),
    not(holders.contains(c)),
    or { not(checkVersion), seen.get(c) == version },
    holders' = holders.union(Set(c)),
    version' = version + 1,
    seen' = seen,
    seenFree' = seenFree,
  }

  action stutter = all {
    version' = version, holders' = holders, seen' = seen, seenFree' = seenFree,
  }

  action stepWith(checkVersion: bool): bool = {
    nondet c = CLIENTS.oneOf()
    any { read(c), write(c, checkVersion), stutter }
  }
  action step = stepWith(false)        // version を照合しない実装
  action stepSafe = stepWith(true)     // version を照合する実装

  // 満たす結果：一つの枠を確定するのは一人まで
  val atMostOneHolder = holders.size() <= 1
  // 空振りの確認：確定まで実際に届く
  val someoneHolds = holders.size() >= 1

  // 二人が空きを読んだ後、先に書いた一人だけが確定し、後の一人の書き込みは version の照合で拒まれる
  run bothReadThenWriteTest =
    init.then(read("A")).then(read("B")).then(write("A", true)).then(write("B", true).fail())
}
