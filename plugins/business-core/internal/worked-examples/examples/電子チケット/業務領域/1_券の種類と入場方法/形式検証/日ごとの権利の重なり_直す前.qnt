// 日ごとの権利の重なり.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。結果は、検証の記録.md にある。
module one_day_rights_before {
  type State = {
    onSale: bool,
    offline: bool,            // 会場で、オフライン入場を認めている
    days: int,                // 種類に入っている会場の権利一つを使える日の数。まだ決めていなければ 0
    changingOffline: Set[bool],     // 確定を待つ、入場方法の変更
    changingDays: Set[int],         // 確定を待つ、中身の変更
    starting: Set[(bool, int)],     // 確定を待つ売り始めが読んだ、オフライン入場と日の数
  }
  var s: State

  pure def oneDay(offline: bool, days: int): bool = offline implies days <= 1

  // まだ決めていない種類か、もう決めた種類かから始める。
  action init = { nondet n = Set(0, 1).oneOf() initWith(n) }
  action initWith(n: int): bool = s' = {
    onSale: false, offline: false, days: n, changingOffline: Set(), changingDays: Set(), starting: Set(),
  }
  action readForOffline(o: bool): bool = all { not(s.onSale), s.changingOffline == Set(), s' = { ...s, changingOffline: Set(o) } }
  action confirmOffline = {
    nondet o = s.changingOffline.oneOf()
    s' = if (s.onSale) { ...s, changingOffline: Set() } else { ...s, offline: o, changingOffline: Set() }
  }
  action readForDays(n: int): bool = all { oneDay(s.offline, n), not(s.onSale) or s.days == 0, s.changingDays == Set(), s' = { ...s, changingDays: Set(n) } }
  // 確定の時点のオフライン入場で判定し直し、日をまたぐ権利なら拒む。もう決めた種類は、売り始めていれば拒む。
  action confirmDays = {
    nondet n = s.changingDays.oneOf()
    s' = if (oneDay(s.offline, n) and (not(s.onSale) or s.days == 0)) { ...s, days: n, changingDays: Set() } else { ...s, changingDays: Set() }
  }
  action readForStart = all { not(s.onSale), s.starting == Set(), oneDay(s.offline, s.days), s' = { ...s, starting: Set((s.offline, s.days)) } }
  // 読んだ入場方法か中身が変わっていれば拒む。
  action confirmStart = {
    nondet seen = s.starting.oneOf()
    s' = if (seen == (s.offline, s.days)) { ...s, onSale: true, starting: Set() } else { ...s, starting: Set() }
  }
  action stutter = s' = s
  // 今の決まりのまま。
  action stepAsAgreed = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOffline, readForDays(n), confirmDays, readForStart, confirmStart, stutter }
  }
  action step = stepAsAgreed

  // 中身の変更を確定する時に、オフライン入場で判定し直さない。
  action confirmDaysStale = {
    nondet n = s.changingDays.oneOf()
    s' = if (not(s.onSale) or s.days == 0) { ...s, days: n, changingDays: Set() } else { ...s, changingDays: Set() }
  }
  action stepStaleDays = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOffline, readForDays(n), confirmDaysStale, readForStart, confirmStart, stutter }
  }
  // 売り始めを確定する時に、読んだ内容のままかを確かめない。
  action confirmStartStale = all { s.starting != Set(), s' = { ...s, onSale: true, starting: Set() } }
  action stepStaleStart = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOffline, readForDays(n), confirmDays, readForStart, confirmStartStale, stutter }
  }
  // 入場方法の変更を確定する時に、売り始めていないことを確かめない。
  action confirmOfflineStale = {
    nondet o = s.changingOffline.oneOf()
    s' = { ...s, offline: o, changingOffline: Set() }
  }
  action stepOfflineAfterStart = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOfflineStale, readForDays(n), confirmDays, readForStart, confirmStart, stutter }
  }

  // 売り始めを読む時に、使える日が一日だけかを確かめない。
  action readForStartUnchecked = all { not(s.onSale), s.starting == Set(), s' = { ...s, starting: Set((s.offline, s.days)) } }
  action stepStartWithoutCheck = {
    nondet o = Set(true, false).oneOf()
    nondet n = Set(1, 2).oneOf()
    any { readForOffline(o), confirmOffline, readForDays(n), confirmDays, readForStartUnchecked, confirmStart, stutter }
  }

  val offlineRightsForOneDay = s.onSale implies oneDay(s.offline, s.days)
}
