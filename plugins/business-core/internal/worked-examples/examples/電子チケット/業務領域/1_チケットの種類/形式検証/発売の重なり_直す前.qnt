// 発売の重なりから、条件を一つずつ外す。
module release_overlap_before {
  import release_overlap.* from "./発売の重なり"

  // 発売が成立する時に、発売済みかと中止済みかを確かめ直さない。
  action stepAsRead = stepWith(true, false)
  // 設定の変更が成立する時に、発売済みかを確かめ直さない。
  action stepChangeAsRead = stepWith(false, true)

  // 価格だけを先に残し、入れるエリアを後から残す。
  action priceOnly(r: str): bool = all {
    s.waiting.get(r) != Set(), releasable,
    s' = { ...s, released: Set({ ...WANTED.get(r), areas: Set() }) },
  }
  action fillAreas(r: str): bool = all {
    s.released == Set({ ...WANTED.get(r), areas: Set() }),
    s' = { ...s, waiting: s.waiting.set(r, Set()), released: Set(WANTED.get(r)) },
  }
  action stepInTwoParts = {
    nondet r = REQUESTS.oneOf()
    any { read(r), priceOnly(r), fillAreas(r), readChange, confirmChange(false), cancel, buy, s' = s }
  }

  run overwrittenTest =
    init.then(read("a")).then(read("b")).then(confirm("a", true)).then(buy).then(confirm("b", true))
      .expect(not(termsKept))
  run releasedAfterCancelTest =
    init.then(read("a")).then(cancel).then(confirm("a", true)).expect(not(noReleaseAfterCancel))
  run settingChangedTest =
    init.then(readChange).then(read("a")).then(confirm("a", false)).then(buy).then(confirmChange(true))
      .expect(not(settingKept))
  run boughtWithoutAreasTest =
    init.then(read("a")).then(priceOnly("a")).then(buy).expect(not(termsWhole))
}
