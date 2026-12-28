// 発売の重なりから、条件を一つずつ外す。
module release_overlap_before {
  import release_overlap.* from "./発売の重なり"

  // 発売が成立する時に、中止されていないかと、日時が決まったかを確かめ直さない。
  // 破れる性質：noReleaseAfterCancel、acceptedWhenOk、refusedWhenNot
  action stepReleaseAsRead = stepWith(Set("発売"))
  // 修正、削除、日時の変更が成立する時に、発売済みかを確かめ直さない。
  // 破れる性質：修正と削除は termsKept、日時は dayKept
  action stepEditAsRead = stepWith(Set("修正"))
  action stepRemoveAsRead = stepWith(Set("削除"))
  action stepDateAsRead = stepWith(Set("日時"))

  // 修正で、価格だけを先に残し、入れるエリアを後から残す。
  // 破れる性質：termsWhole
  action priceOnly = all {
    s.waiting.get("修正") != Set(), allowed("修正"), s.terms == FIRST,
    s' = { ...s, terms: { ...FIRST, price: EDITED.price } },
  }
  action stepInTwoParts = any { priceOnly, step }

  run releasedAfterCancelTest =
    init.then(done("日時")).then(read("発売")).then(cancel).then(confirm("発売", Set("発売")))
      .expect(not(noReleaseAfterCancel))
  run releasedAfterRemovedTest =
    init.then(done("日時")).then(read("発売")).then(done("削除")).then(confirm("発売", Set("発売")))
      .expect(not(refusedWhenNot) and not(termsKept))
  run overwrittenTest =
    init.then(done("日時")).then(read("修正")).then(done("発売")).then(confirm("修正", Set("修正")))
      .expect(not(termsKept))
  run dayChangedTest =
    init.then(done("日時")).then(read("日時")).then(done("発売")).then(confirm("日時", Set("日時")))
      .expect(not(dayKept))
  run releasedHalfEditedTest =
    init.then(done("日時")).then(read("修正")).then(priceOnly).then(done("発売")).expect(not(termsWhole))
}
