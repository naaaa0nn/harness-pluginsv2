// 発売の重なりから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module release_overlap_before {
  import release_overlap.* from "./発売の重なり"

  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // 発売が成立する時に、中止、日時、見た発売内容を確かめ直さない。
  // 破れる性質：noReleaseAfterCancel、releasedBeforeEnd、releasedAsSeen、refusedWhenNot
  action stepReleaseAsRead = stepWith({ ...NOW, asRead: Set("発売") })
  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // チケット種別の永続化「操作の競合」：発売されていれば、修正と削除を断る
  // 修正が成立する時に、発売済みかを確かめ直さない。
  // 破れる性質：termsKept
  action stepEditAsRead = stepWith({ ...NOW, asRead: Set("修正") })
  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // チケット種別の永続化「操作の競合」：発売されていれば、修正と削除を断る
  // 削除が成立する時に、発売済みかを確かめ直さない。
  // 破れる性質：termsKept
  action stepRemoveAsRead = stepWith({ ...NOW, asRead: Set("削除") })
  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // チケット種別の永続化「操作の競合」：発売されていれば、開催の日時の変更を断る
  // 開催の日時の変更が成立する時に、発売済みかを確かめ直さない。
  // 破れる性質：dayKept
  action stepDateAsRead = stepWith({ ...NOW, asRead: Set("開催の日時の変更") })
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者は、自分が確認した発売内容のままチケット種別を発売する。
  // 主催者が見た発売内容から変わっていても、今の条件で発売する。
  // 破れる性質：releasedAsSeen
  action stepReleaseUnseen = stepWith({ ...NOW, unseen: true })
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、販売期間の終了時刻ちょうどから発売を断る。
  // 販売期間が終わっていても発売する。
  // 破れる性質：releasedBeforeEnd
  action stepReleaseLate = stepWith({ ...NOW, late: true })
  // チケット種別の永続化「再送への応答」：依頼した人の望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 依頼どおりになっている依頼を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, refuseTwice: true })
  // チケット種別の永続化「再送への応答」：依頼した人の望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 二度目の発売も成立させる。
  // 破れる性質：firstReleaseKept
  action stepReleaseAgain = stepWith({ ...NOW, releaseAgain: true })

  // チケット種別の業務知識「発売後の変更と削除」：発売する前なら、主催者は、チケット種別を直すことも消すこともできる。
  // 中止した開催では、まだ発売していないチケット種別を直すことも消すことも断る。
  // 破れる性質：acceptedWhenOk
  action stepCancelFreezes = stepWith({ ...NOW, cancelFreezes: true })

  // チケット種別の永続化「保存の保証」：一緒に確定すること：登録と修正では、チケット種別の一行と、入場できるエリアの全部の行。
  // 修正で、価格だけを先に残し、入場できるエリアを後から残す。
  // 破れる性質：termsWhole
  action priceOnly = all {
    s.waiting.get("修正").exists(r => fits("修正", r, NOW)), s.terms == FIRST,
    s' = { ...s, terms: { ...FIRST, price: EDITED.price } },
  }
  action stepInTwoParts = any { priceOnly, step }

  run releasedAfterCancelTest =
    init.then(done("開催の日時の変更")).then(read("発売")).then(cancel).then(confirm("発売", { ...NOW, asRead: Set("発売") }))
      .expect(not(noReleaseAfterCancel))
  run releasedAfterRemovedTest =
    init.then(done("開催の日時の変更")).then(read("発売")).then(done("削除")).then(confirm("発売", { ...NOW, asRead: Set("発売") }))
      .expect(not(refusedWhenNot) and not(termsKept))
  run overwrittenTest =
    init.then(done("開催の日時の変更")).then(read("修正")).then(done("発売")).then(confirm("修正", { ...NOW, asRead: Set("修正") }))
      .expect(not(termsKept))
  run dayChangedTest =
    init.then(done("開催の日時の変更")).then(read("開催の日時の変更")).then(done("発売")).then(confirm("開催の日時の変更", { ...NOW, asRead: Set("開催の日時の変更") }))
      .expect(not(dayKept))
  run releasedHalfEditedTest =
    init.then(done("開催の日時の変更")).then(read("修正")).then(priceOnly).then(done("発売")).expect(not(termsWhole))
}
