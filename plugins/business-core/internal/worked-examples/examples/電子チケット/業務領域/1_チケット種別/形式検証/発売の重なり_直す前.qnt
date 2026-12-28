// 発売の重なりから、条件を一つずつ外す。
module release_overlap_before {
  import release_overlap.* from "./発売の重なり"

  // 発売が成立する時に、中止、日時、見た発売内容を確かめ直さない。
  // 破れる性質：noReleaseAfterCancel、releasedBeforeEnd、releasedAsSeen、refusedWhenNot
  action stepReleaseAsRead = stepWith({ ...NOW, asRead: Set("発売") })
  // 修正、削除、日時の変更が成立する時に、発売済みかを確かめ直さない。
  // 破れる性質：修正と削除は termsKept、日時は dayKept
  action stepEditAsRead = stepWith({ ...NOW, asRead: Set("修正") })
  action stepRemoveAsRead = stepWith({ ...NOW, asRead: Set("削除") })
  action stepDateAsRead = stepWith({ ...NOW, asRead: Set("日時") })
  // 主催者が見た発売内容から変わっていても、今の条件で発売する。
  // 破れる性質：releasedAsSeen
  action stepReleaseUnseen = stepWith({ ...NOW, unseen: true })
  // 販売期間が終わっていても発売する。
  // 破れる性質：releasedBeforeEnd
  action stepReleaseLate = stepWith({ ...NOW, late: true })
  // 依頼どおりになっている依頼を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, refuseTwice: true })
  // 二度目の発売も成立させる。
  // 破れる性質：firstReleaseKept
  action stepReleaseAgain = stepWith({ ...NOW, releaseAgain: true })

  // 中止した開催では、まだ発売していないチケット種別を直すことも消すことも断る。
  // 破れる性質：acceptedWhenOk
  action stepCancelFreezes = stepWith({ ...NOW, cancelFreezes: true })

  // 修正で、価格だけを先に残し、入場できるエリアを後から残す。
  // 破れる性質：termsWhole
  action priceOnly = all {
    s.waiting.get("修正").exists(r => fits("修正", r, NOW)), s.terms == FIRST,
    s' = { ...s, terms: { ...FIRST, price: EDITED.price } },
  }
  action stepInTwoParts = any { priceOnly, step }

  run releasedAfterCancelTest =
    init.then(done("日時")).then(read("発売")).then(cancel).then(confirm("発売", { ...NOW, asRead: Set("発売") }))
      .expect(not(noReleaseAfterCancel))
  run releasedAfterRemovedTest =
    init.then(done("日時")).then(read("発売")).then(done("削除")).then(confirm("発売", { ...NOW, asRead: Set("発売") }))
      .expect(not(refusedWhenNot) and not(termsKept))
  run overwrittenTest =
    init.then(done("日時")).then(read("修正")).then(done("発売")).then(confirm("修正", { ...NOW, asRead: Set("修正") }))
      .expect(not(termsKept))
  run dayChangedTest =
    init.then(done("日時")).then(read("日時")).then(done("発売")).then(confirm("日時", { ...NOW, asRead: Set("日時") }))
      .expect(not(dayKept))
  run releasedHalfEditedTest =
    init.then(done("日時")).then(read("修正")).then(priceOnly).then(done("発売")).expect(not(termsWhole))
}
