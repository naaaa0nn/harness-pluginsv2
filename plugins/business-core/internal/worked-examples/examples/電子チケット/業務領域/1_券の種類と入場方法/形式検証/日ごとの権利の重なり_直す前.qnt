// 入場方法を変えること、種類の中身を変えること、売り始めることが重なっても、日をまたいで使えるオフライン入場の権利を売らないか（直す前）。
// 確かめる決まり、性質、捨てたものは「日ごとの権利の重なり.qnt」と同じである。そこから、条件を一つずつ外した形を並べる。
//
//   quint run "日ごとの権利の重なり_直す前.qnt" --step=stepStaleDays --invariant=offlineRightsForOneDay
//     → 違反。BDD-EVENT-SETTINGS-020 の重なりで、オフライン入場ではないと読んだ中身の変更が、売り始めた後に確定する。
//   quint run "日ごとの権利の重なり_直す前.qnt" --step=stepStaleStart --invariant=offlineRightsForOneDay
//     → 違反。売り始めが読んだ後に会場がオフライン入場に変わり、二日使える権利を売り始める。
//   quint run "日ごとの権利の重なり_直す前.qnt" --step=stepOfflineAfterStart --invariant=offlineRightsForOneDay
//     → 違反。売り始めた後に会場がオフライン入場に変わり、売った券の権利が二日使える。
module one_day_rights_before {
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
  action step = stepStaleDays

  // 案1：中身の変更を確定する時に、オフライン入場で判定し直さない。
  action confirmDaysStale = {
    nondet n = s.changingDays.oneOf()
    s' = { ...s, days: n, changingDays: Set() }
  }
  action stepStaleDays = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOffline, readForDays(n), confirmDaysStale, readForStart, confirmStart, stutter }
  }
  // 案2：売り始めを確定する時に、読んだ内容のままかを確かめない。
  action confirmStartStale = all { s.starting != Set(), s' = { ...s, onSale: true, starting: Set() } }
  action stepStaleStart = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOffline, readForDays(n), confirmDays, readForStart, confirmStartStale, stutter }
  }
  // 案3：入場方法の変更を確定する時に、売り始めていないことを確かめない。
  action confirmOfflineStale = {
    nondet o = s.changingOffline.oneOf()
    s' = { ...s, offline: o, changingOffline: Set() }
  }
  action stepOfflineAfterStart = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOfflineStale, readForDays(n), confirmDays, readForStart, confirmStart, stutter }
  }

  val offlineRightsForOneDay = s.onSale implies oneDay(s.offline, s.days)
}
