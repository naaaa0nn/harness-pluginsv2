// 発売とエリアの重なりから、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module area_overlap_before {
  import area_overlap.* from "./発売とエリアの重なり"

  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // 入場の永続化「操作の競合」：発売されていれば、エリアを足すことを断る
  // 入場の永続化「操作の競合」：会場ができていれば、別の会場を足すことを断る
  // エリアを足すことを、読んだ時の答えで決める。
  // 破れる性質：areasKept、oneVenue、acceptedWhenOk
  action stepAddAsRead = stepWith({ ...NOW, asRead: Set("エリアを足す") })
  // チケット種別の永続化「操作の競合」：発売が、チケット種別の修正や削除、開催の日時の変更、エリアを足すことや、退場を記録するかの設定の変更、開催の中止と重なっても、先に成立した結果を見てから、後の答えを決める。
  // 入場の永続化「操作の競合」：発売されていれば、退場を記録するかの設定の変更を断る
  // 退場を記録するかの設定の変更を、読んだ時の答えで決める。
  // 破れる性質：settingKept
  action stepSettingAsRead = stepWith({ ...NOW, asRead: Set("退場を記録するかの設定の変更") })
  // 入場の業務知識「エリアと退場を記録するかの設定」：その開催のチケット種別を一つでも発売した後に、エリアを足そうとしている
  // 入場の業務知識「エリアと退場を記録するかの設定」：そのエリアに入場できるチケット種別を一つでも発売した後に、退場を記録するかの設定を変えようとしている
  // 発売した後でも、エリアを足せるか、退場を記録するかの設定を変えられる。
  // 破れる性質：areasKept、settingKept
  action stepAfterRelease = stepWith({ ...NOW, off: Set("発売") })
  // 入場の永続化「保存の保証」：発売したチケット種別では入場できないエリアの、退場を記録するかの設定を変えること。
  // どのチケット種別でも一つ発売したら、すべてのエリアの設定を変えられない。
  // 破れる性質：acceptedWhenOk
  action stepAnyKindFreezes = stepWith({ ...NOW, off: Set("どのチケット種別でも") })
  // 入場の業務知識「エリア」：一つの開催に、会場は一つだけである。
  // 会場を二つ足せる。
  // 破れる性質：oneVenue
  action stepTwoVenues = stepWith({ ...NOW, off: Set("会場は一つ") })
  // 入場の業務知識「エリア」：主催者は、会場内のエリアの中に、さらにエリアを作ることはできない。
  // 会場内のエリアの中に、エリアを足せる。
  // 破れる性質：oneVenue
  action stepNested = stepWith({ ...NOW, off: Set("会場内のエリアの中") })
  // 入場の永続化「保存の保証」：操作する人が、その開催の主催者であること。
  // 主催者でない人も変えられる。
  // 破れる性質：onlyByOrganizer
  action stepAnyone = stepWith({ ...NOW, off: Set("主催者") })

  // チケット種別の業務知識「登録・変更・削除・発売の条件」：主催者は、自分が確認した発売内容のままチケット種別を発売する。
  // 発売で、主催者が見たエリアと退場を記録するかの設定から変わったかを比べない。
  // 破れる性質：releasedAsSeen
  action stepReleaseUnseen = stepWith({ ...NOW, off: Set("見た発売内容") })
  // 入場の永続化「エリアの用意の再送への応答」：依頼どおりになっていることは断らないという決まりを、エリアの用意にも当てはめる。
  // 依頼どおりになっている依頼を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, off: Set("二度目を断る") })
  // 入場の永続化「エリアの用意の再送への応答」：足すエリアのarea_idは、主催者が足し始めた時に決め、送り直すときも同じ値を使う。
  // 二度届いた依頼を見分けず、別の会場内のエリアとして足す。
  // 破れる性質：addedOnce
  action stepAddTwin = stepWith({ ...NOW, off: Set("見分けない") })

  run addedAfterReleaseTest =
    init.then(done("エリアを足す", "会場")).then(read(2, "エリアを足す", "エリアA", true)).then(done("発売", "チケット種別A"))
      .then(confirm(2, { ...NOW, asRead: Set("エリアを足す") })).expect(not(areasKept))
  run settingChangedTest =
    init.then(done("エリアを足す", "会場")).then(read(2, "退場を記録するかの設定の変更", "会場", true)).then(done("発売", "チケット種別A"))
      .then(confirm(2, { ...NOW, asRead: Set("退場を記録するかの設定の変更") })).expect(not(settingKept))
}
