// 入場方法を変えること、種類の中身を変えること、売り始めることが重なっても、日をまたいで使えるオフライン入場の権利を売らないか（直した後）。
// 確かめる決まりと性質：
//   券の種類の業務知識「状態不変条件3」、BDD-EVENT-SETTINGS-018、020 → offlineRightsForOneDay
//
// 三つの操作を、どれも「読む」と「確定する」の二歩に分ける。
// 中身の変更は、確定の時点のオフライン入場で判定し直す。売り始めは、読んだ入場方法か中身が変わっていれば拒む。入場方法の変更は、売り始めていれば拒む。
//
// 捨てたもの：外側のエリア（「外側の権利の重なり.qnt」で調べる）、値段と回数、認証手段。エリアは会場だけで、種類は一つ、使える日は1日か2日、重なる操作は、それぞれ一件である。
// 売り始める前は、オフライン入場に変えた後に、日をまたぐ権利が残ってよい。日ごとに分けるまで売れないだけだからである。
//
//   offlineRightsForOneDay 売り始めた後は、オフライン入場を認めるエリアの権利を使える日は、一日だけである
//
//   quint verify "日ごとの権利の重なり.qnt" --backend=tlc --invariants offlineRightsForOneDay → 違反なし
//   quint test "日ごとの権利の重なり.qnt" → 前件に届く例
module one_day_rights {
  type State = {
    onSale: bool,
    offline: bool,            // 会場で、オフライン入場を認めている
    days: int,                // 種類に入っている会場の権利一つを使える日の数
    changingOffline: Set[bool],     // 確定を待つ、入場方法の変更
    changingDays: Set[int],         // 確定を待つ、中身の変更
    starting: Set[(bool, int)],     // 確定を待つ売り始めが読んだ、オフライン入場と日の数
  }
  var s: State

  pure def oneDay(offline: bool, days: int): bool = offline implies days == 1

  action init = s' = {
    onSale: false, offline: false, days: 1, changingOffline: Set(), changingDays: Set(), starting: Set(),
  }
  action readForOffline(o: bool): bool = all { not(s.onSale), s.changingOffline == Set(), s' = { ...s, changingOffline: Set(o) } }
  action confirmOffline = {
    nondet o = s.changingOffline.oneOf()
    s' = if (s.onSale) { ...s, changingOffline: Set() } else { ...s, offline: o, changingOffline: Set() }
  }
  action readForDays(n: int): bool = all { oneDay(s.offline, n), s.changingDays == Set(), s' = { ...s, changingDays: Set(n) } }
  // 確定の時点のオフライン入場で判定し直し、日をまたぐ権利なら拒む。
  action confirmDays = {
    nondet n = s.changingDays.oneOf()
    s' = if (oneDay(s.offline, n)) { ...s, days: n, changingDays: Set() } else { ...s, changingDays: Set() }
  }
  action readForStart = all { not(s.onSale), s.starting == Set(), oneDay(s.offline, s.days), s' = { ...s, starting: Set((s.offline, s.days)) } }
  // 読んだ入場方法か中身が変わっていれば拒む。
  action confirmStart = {
    nondet seen = s.starting.oneOf()
    s' = if (seen == (s.offline, s.days)) { ...s, onSale: true, starting: Set() } else { ...s, starting: Set() }
  }
  action stutter = s' = s
  action step = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOffline, readForDays(n), confirmDays, readForStart, confirmStart, stutter }
  }

  val offlineRightsForOneDay = s.onSale implies oneDay(s.offline, s.days)

  // 前件に届く例
  // BDD-EVENT-SETTINGS-020：二日使える権利の中身を読んだ後に、会場がオフライン入場に変わる。中身の変更は拒まれる。
  run offlineBeforeDaysTest =
    init.then(readForDays(2)).then(readForOffline(true)).then(confirmOffline).then(confirmDays).expect(s.offline and s.days == 1)
  // BDD-EVENT-SETTINGS-018：オフライン入場の会場には、二日使える権利を、読んだ時点で決められない。
  run twoDaysOfflineTest = init.then(readForOffline(true)).then(confirmOffline).then(readForDays(2)).fail()
  // オンライン入場の会場なら、二日使える権利を売れる。
  run twoDaysOnlineTest = init.then(readForDays(2)).then(confirmDays).then(readForStart).then(confirmStart).expect(s.onSale and s.days == 2)
  // 二日使える権利を決めた後に、会場がオフライン入場に変わると、日ごとに分けるまで売れない。
  run splitThenSoldTest =
    init.then(readForDays(2)).then(confirmDays).then(readForStart).then(readForOffline(true)).then(confirmOffline).then(confirmStart).expect(not(s.onSale))
      .then(readForDays(1)).then(confirmDays).then(readForStart).then(confirmStart).expect(s.onSale and s.offline)
}
