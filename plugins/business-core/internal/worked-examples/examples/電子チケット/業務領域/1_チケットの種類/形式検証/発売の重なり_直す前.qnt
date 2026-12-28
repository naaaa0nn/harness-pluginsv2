// 発売の重なりから、条件を一つずつ外す。
module release_overlap_before {
  import release_overlap.* from "./発売の重なり"

  // 発売が成立する時に、中止されていないかを確かめ直さない。
  action stepReleaseAsRead = stepWith(Set("発売"))
  // 修正、日時の変更、退場の設定の変更が成立する時に、発売済みかを確かめ直さない。
  action stepEditAsRead = stepWith(Set("修正"))
  action stepDateAsRead = stepWith(Set("日時"))
  action stepSettingAsRead = stepWith(Set("退場"))

  // 修正で、価格だけを先に残し、入れるエリアを後から残す。
  action priceOnly = all {
    s.waiting.get("修正") != Set(), allowed("修正"), s.terms == FIRST,
    s' = { ...s, terms: { ...FIRST, price: EDITED.price } },
  }
  action fillAreas = all {
    allowed("修正"), s.terms.price == EDITED.price,
    s' = { ...s, waiting: s.waiting.set("修正", Set()), terms: EDITED },
  }
  action stepInTwoParts = any { priceOnly, fillAreas, step }

  run releasedAfterCancelTest =
    init.then(read("発売")).then(cancel).then(confirm("発売", Set("発売"))).expect(not(noReleaseAfterCancel))
  run overwrittenTest =
    init.then(read("修正")).then(done("発売")).then(buy).then(confirm("修正", Set("修正"))).expect(not(termsKept))
  run dayChangedTest =
    init.then(read("日時")).then(done("発売")).then(buy).then(confirm("日時", Set("日時"))).expect(not(dayKept))
  run settingChangedTest =
    init.then(read("退場")).then(done("発売")).then(buy).then(confirm("退場", Set("退場"))).expect(not(settingKept))
  run boughtHalfEditedTest =
    init.then(read("修正")).then(priceOnly).then(done("発売")).then(buy).expect(not(termsWhole))
}
