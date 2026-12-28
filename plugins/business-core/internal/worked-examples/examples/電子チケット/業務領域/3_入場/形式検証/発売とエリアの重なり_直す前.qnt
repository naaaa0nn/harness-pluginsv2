// 発売とエリアの重なりから、条件を一つずつ外す。
module area_overlap_before {
  import area_overlap.* from "./発売とエリアの重なり"

  // エリアを足すことを、読んだ時の答えで決める。
  // 破れる性質：areasKept、oneVenue、acceptedWhenOk
  action stepAddAsRead = stepWith({ ...NOW, asRead: Set("足す") })
  // 退場を記録するかの設定の変更を、読んだ時の答えで決める。
  // 破れる性質：settingKept
  action stepSettingAsRead = stepWith({ ...NOW, asRead: Set("設定") })
  // 発売した後でも、エリアを足せるか、退場を記録するかの設定を変えられる。
  // 破れる性質：areasKept、settingKept
  action stepAfterRelease = stepWith({ ...NOW, off: Set("発売") })
  // どのチケット種別でも一つ発売したら、すべてのエリアの設定を変えられない。
  // 破れる性質：acceptedWhenOk
  action stepAnyKindFreezes = stepWith({ ...NOW, off: Set("どの種類でも") })
  // 会場を二つ足せる。
  // 破れる性質：oneVenue
  action stepTwoVenues = stepWith({ ...NOW, off: Set("会場は一つ") })
  // 会場内のエリアの中に、エリアを足せる。
  // 破れる性質：oneVenue
  action stepNested = stepWith({ ...NOW, off: Set("中の中") })
  // 主催者でない人も変えられる。
  // 破れる性質：onlyByOrganizer
  action stepAnyone = stepWith({ ...NOW, off: Set("主催者") })

  // 発売で、主催者が見たエリアと退場を記録するかの設定から変わったかを比べない。
  // 破れる性質：releasedAsSeen
  action stepReleaseUnseen = stepWith({ ...NOW, off: Set("見た内容") })
  // 依頼どおりになっている依頼を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, off: Set("二度目を断る") })
  // 二度届いた依頼を見分けず、別の会場内のエリアとして足す。
  // 破れる性質：addedOnce
  action stepAddTwin = stepWith({ ...NOW, off: Set("見分けない") })

  run addedAfterReleaseTest =
    init.then(done("足す", "会場")).then(read(2, "足す", "エリアA", true)).then(done("発売", "種類A"))
      .then(confirm(2, { ...NOW, asRead: Set("足す") })).expect(not(areasKept))
  run settingChangedTest =
    init.then(done("足す", "会場")).then(read(2, "設定", "会場", true)).then(done("発売", "種類A"))
      .then(confirm(2, { ...NOW, asRead: Set("設定") })).expect(not(settingKept))
}
