// 発売の重なりから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module release_overlap_before {
  import release_overlap.* from "./発売の重なり"

  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // 発売が成立する時に、中止、日時、見た発売内容を確かめ直さない。
  // 破れる性質：refusedWhenNot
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
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が確認した発売内容からいずれかの項目が変わっていれば、プロダクトは発売を断る。
  // 価格が変わったかを比べない。
  // 破れる性質：refusedWhenNot
  action stepUnseenPrice = stepWith({ ...NOW, unseen: Set("価格") })
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が確認した発売内容からいずれかの項目が変わっていれば、プロダクトは発売を断る。
  // 入場できるエリアが変わったかを比べない。
  // 破れる性質：refusedWhenNot
  action stepUnseenAreas = stepWith({ ...NOW, unseen: Set("入場できるエリア") })
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が確認した発売内容からいずれかの項目が変わっていれば、プロダクトは発売を断る。
  // 販売枚数が変わったかを比べない。
  // 破れる性質：refusedWhenNot
  action stepUnseenSaleLimit = stepWith({ ...NOW, unseen: Set("販売枚数") })
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が確認した発売内容からいずれかの項目が変わっていれば、プロダクトは発売を断る。
  // 保有上限枚数が変わったかを比べない。
  // 破れる性質：refusedWhenNot
  action stepUnseenPersonLimit = stepWith({ ...NOW, unseen: Set("保有上限枚数") })
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者が確認した発売内容からいずれかの項目が変わっていれば、プロダクトは発売を断る。
  // 開催の日時が変わったかを比べない。
  // 破れる性質：refusedWhenNot
  action stepUnseenDay = stepWith({ ...NOW, unseen: Set("開催の日時") })
  // チケット種別の業務知識「登録・変更・削除・発売の条件」：プロダクトは、販売期間の終了時刻ちょうどから発売を断る。
  // 販売期間が終わっていても発売する。
  // 破れる性質：refusedWhenNot
  action stepReleaseLate = stepWith({ ...NOW, late: true })
  // 開催の中止の業務連携「許さない状態の組み合わせ」：中止された開催では、チケット種別の発売もチケットの購入も成立しない。
  // 中止された開催のチケット種別も発売する。
  // 破れる性質：refusedWhenNot
  action stepReleaseCancelled = stepWith({ ...NOW, afterCancel: true })
  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 依頼どおりになっている依頼を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, refuseTwice: true })
  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 二度目の発売も成立させる。
  // 破れる性質：recordKept
  action stepReleaseAgain = stepWith({ ...NOW, releaseAgain: true })
  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 再送への応答の表を、操作と性質の両方で同じように読み違え、もう成り立っている依頼を断る。
  // 破れる性質：resentAnswered
  action stepMisread = stepWith({ ...NOW, misread: Set("発売") })
  // チケット種別の永続化「再送への応答」：登録を始めた時に決めたtype_idのチケット種別が、もうある
  // もう一度届いた登録で、今の条件を書き換える。
  // 破れる性質：recordKept
  action stepRegisterAgain = stepWith({ ...NOW, registerAgain: true })

  // チケット種別の業務知識「発売後の変更と削除」：発売する前なら、主催者は、チケット種別を直すことも消すこともできる。
  // 中止した開催では、まだ発売していないチケット種別を直すことも消すことも断る。
  // 破れる性質：acceptedWhenOk
  action stepCancelFreezes = stepWith({ ...NOW, cancelFreezes: true })

  // チケット種別の永続化「保存の保証」：一緒に確定すること：登録と修正では、チケット種別の一行と、入場できるエリアの全部の行。
  // 修正で、価格だけを先に残し、入場できるエリアを後から残す。
  // 破れる性質：termsWhole
  action priceOnly = all {
    SLOTS.exists(i => s.waiting.get(i).exists(r => r.kind == "修正" and r.terms == EDITED and fits(r, NOW))), s.terms == FIRST,
    s' = { ...s, terms: { ...FIRST, price: EDITED.price }, faults: Set() },
  }
  action stepInTwoParts = any { priceOnly, step }

  run releasedAfterCancelTest = ready.then(read(1, "発売", FIRST, 0)).then(cancel).then(confirm(1, { ...NOW, asRead: Set("発売") }))
    .expect(s.released != Set() and not(refusedWhenNot))
  run releasedAfterRemovedTest = ready.then(read(2, "発売", FIRST, 0)).then(remove).then(confirm(2, { ...NOW, asRead: Set("発売") }))
    .expect(not(refusedWhenNot) and not(termsKept))
  // 読み違いが操作と性質で同じだと、表を使う性質は、どれも違反にならない。
  run misreadTest = ready.then(release).then(read(1, "発売", FIRST, 0)).then(confirm(1, { ...NOW, misread: Set("発売") }))
    .expect(s.answer == "断った" and sameAnswer and refusedWhenNot and acceptedWhenOk and not(resentAnswered))
  run overwrittenTest = ready.then(read(2, "修正", EDITED, 0)).then(release).then(confirm(2, { ...NOW, asRead: Set("修正") })).expect(not(termsKept))
  run dayChangedTest = ready.then(read(2, "開催の日時の変更", FIRST, 2)).then(release)
    .then(confirm(2, { ...NOW, asRead: Set("開催の日時の変更") })).expect(not(dayKept))
  run releasedHalfEditedTest = ready.then(read(2, "修正", EDITED, 0)).then(priceOnly).then(release).expect(not(termsWhole))
}
