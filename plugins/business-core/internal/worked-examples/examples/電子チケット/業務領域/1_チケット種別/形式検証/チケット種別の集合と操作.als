// チケット種別の抽象モデルのうち、集合、関係、分割と、一つの操作の前後で不変条件が保たれるかを調べる。
// 記号（I1、A1 など）と操作の名前は、チケット種別の抽象モデルのものである。
module ticket_type_sets
open util/ordering[Time] as ord
open util/ordering[Day] as days

sig Day {}
sig Time { day: one Day }                      // 時刻と、その日
sig Person {}
sig Value {}                                   // 価格、販売枚数、保有上限枚数の値。大きさは比べない
sig Event {                                    // 開催
  organizer: one Person,
  var saleFrom: lone Time, var saleTo: lone Time, var opens: lone Time, var closes: lone Time
}
sig Area { at: one Event }                     // エリア
sig Venue in Area {}                           // 会場。残りは、会場内のエリア
sig Kind {                                     // チケット種別。まだ登録していないものも含む
  event: one Event,
  var price: lone Value, var saleLimit: lone Value, var personLimit: lone Value,
  var areas: set Area                          // 入場できるエリア
}
var sig Registered in Kind {}                  // 登録してあるチケット種別
var sig Released in Kind {}                    // 発売したチケット種別
var sig Cancelled in Event {}                  // 中止された開催
one sig By { var who: one Person, var now: one Time }   // 操作を依頼した人と、確定する時刻

fact shape {
  all t: Time - ord/last | lte[t.day, t.next.day]
  all e: Event | one Venue & at.e              // P1 会場は、開催ごとに一つ
}

// ---- 導く値 ----
fun dated: set Event { saleFrom.Time & saleTo.Time & opens.Time & closes.Time }    // 日時の決まった開催
// 購入者が当日たどり着けるエリア。会場の入口を通れなければ、どこにもたどり着けない。
fun reach[k: Kind]: set Area { { a: k.areas & at.(k.event) | some k.areas & Venue & at.(k.event) } }
pred filled[k: Kind] { some k.price and some k.saleLimit and some k.personLimit }
pred ordered[f, t, o, c: Time] { lt[f, t] and lt[t, o] and lt[o, c] and o.day = c.day }

// ---- チケット種別の段階。条件を別々に書く ----
pred draft[k: Kind]    { k in Registered and k not in Released and k.event not in Cancelled }
pred onSale[k: Kind]   { k in Released and k.event not in Cancelled }
pred stopped[k: Kind]  { k in Registered and k.event in Cancelled }

// ---- 不変条件 ----
pred releasedComplete { Released in Registered and all k: Released | filled[k] and k.event in dated }  // I2
pred releasedReachable { all k: Released | some k.areas and k.areas = reach[k] }                      // I3
pred datesInOrder {                                                                                   // I4
  all e: Event | (some e.saleFrom or some e.saleTo or some e.opens or some e.closes) implies
    (e in dated and ordered[e.saleFrom, e.saleTo, e.opens, e.closes])
}
pred inv { releasedComplete and releasedReachable and datesInOrder }
// 次の三つは、一つの操作の前と後を比べる。
pred releasedKept {                                                                                   // I1
  Released in Released'
  all k: Released | k.price' = k.price and k.saleLimit' = k.saleLimit and k.personLimit' = k.personLimit and k.areas' = k.areas
  all e: Released.event | e.saleFrom' = e.saleFrom and e.saleTo' = e.saleTo and e.opens' = e.opens and e.closes' = e.closes
}
pred notReleasedAfterCancel { no (Released' - Released).event & Cancelled }                           // I5
pred releasedBeforeEnd { all k: Released' - Released | lt[By.now, k.event.saleTo] }                   // I7
pred onlyByOrganizer {                                                                                // I6
  all k: Kind | (k in Released iff k in Released') and (k in Registered iff k in Registered')
    and k.price' = k.price and k.saleLimit' = k.saleLimit and k.personLimit' = k.personLimit and k.areas' = k.areas
    or By.who = k.event.organizer
  all e: Event | e.saleFrom' = e.saleFrom and e.saleTo' = e.saleTo and e.opens' = e.opens and e.closes' = e.closes
    or By.who = e.organizer
}

// ---- 外せる条件。off に入れた条件だけを、操作が確かめない ----
abstract sig Rule {}
one sig ByOrganizer, DateBeforeRelease, DateOrder, SameDay, EditBeforeRelease, RemoveBeforeRelease,
  NeedDates, NeedItems, NeedVenue, OwnAreas, NotCancelled, BeforeSaleEnd extends Rule {}

pred keepDates { saleFrom' = saleFrom and saleTo' = saleTo and opens' = opens and closes' = closes }
pred keepTerms { price' = price and saleLimit' = saleLimit and personLimit' = personLimit and areas' = areas }
pred keepKinds { Registered' = Registered and Released' = Released }
pred mine[off: set Rule, e: Event] { ByOrganizer in off or By.who = e.organizer }

// ---- O1 開催の日時を決める、変える ----
pred setDates[off: set Rule, e: Event, f, t, o, c: Time] {
  mine[off, e]
  DateBeforeRelease in off or no event.e & Released
  DateOrder in off or (lt[f, t] and lt[t, o] and lt[o, c])
  SameDay in off or o.day = c.day
  saleFrom' = saleFrom ++ e -> f and saleTo' = saleTo ++ e -> t and opens' = opens ++ e -> o and closes' = closes ++ e -> c
  keepTerms and keepKinds and Cancelled' = Cancelled
}
// ---- O2 チケット種別を登録する、直す。項目は、決まっていなくてもよい ----
pred edit[off: set Rule, k: Kind] {
  mine[off, k.event]
  EditBeforeRelease in off or k not in Released
  Registered' = Registered + k and Released' = Released
  all o: Kind - k | o.price' = o.price and o.saleLimit' = o.saleLimit and o.personLimit' = o.personLimit and o.areas' = o.areas
  keepDates and Cancelled' = Cancelled
}
// ---- O3 チケット種別を消す ----
pred remove[off: set Rule, k: Kind] {
  mine[off, k.event] and k in Registered
  RemoveBeforeRelease in off or k not in Released
  Registered' = Registered - k and Released' = Released - k
  keepTerms and keepDates and Cancelled' = Cancelled
}
// ---- O4 チケット種別を発売する ----
pred canRelease[off: set Rule, k: Kind] {
  mine[off, k.event] and k in Registered and k not in Released
  NeedDates in off or k.event in dated
  NeedItems in off or filled[k]
  NeedVenue in off or some k.areas & Venue & at.(k.event)
  OwnAreas in off or k.areas in at.(k.event)
  NotCancelled in off or k.event not in Cancelled
  BeforeSaleEnd in off or (some k.event.saleTo implies lt[By.now, k.event.saleTo])
}
pred release[off: set Rule, k: Kind] {
  canRelease[off, k]
  Released' = Released + k and Registered' = Registered
  keepTerms and keepDates and Cancelled' = Cancelled
}
// ---- O5 開催を中止する。条件は、業務連携が定める ----
pred cancel[e: Event] { e not in Cancelled and Cancelled' = Cancelled + e and keepTerms and keepKinds and keepDates }
pred same { keepTerms and keepKinds and keepDates and Cancelled' = Cancelled }

pred oneStep[off: set Rule] {
  (some e: Event, f, t, o, c: Time | setDates[off, e, f, t, o, c])
  or (some k: Kind | edit[off, k] or remove[off, k] or release[off, k])
  or (some e: Event | cancel[e]) or same
}

// ==== 作れる例 ====
run setDatesOne { inv and some e: Event, f, t, o, c: Time | no e.opens and setDates[none, e, f, t, o, c] } for 3 but 5 Time, 2 steps expect 1
run editOne { inv and some k: Registered | edit[none, k] and k.areas' != k.areas } for 3 but 5 Time, 2 steps expect 1
run removeOne { inv and some k: Kind | remove[none, k] } for 3 but 5 Time, 2 steps expect 1
run releaseWithInner { inv and some k: Kind | some k.areas - Venue and release[none, k] } for 3 but 5 Time, 2 steps expect 1
// 同じ開催の別のチケット種別が発売済みでも、直せて、発売できる。
run editNextToReleased { inv and some k: Registered, o: Released | k.event = o.event and edit[none, k] and k.price' != k.price } for 3 but 5 Time, 2 steps expect 1
run releaseNextToReleased { inv and some k: Kind, o: Released | k.event = o.event and release[none, k] } for 3 but 5 Time, 2 steps expect 1
// 開催の日時が決まる前にも、チケット種別を登録できる。
run registerBeforeDates { inv and some k: Kind - Registered | no k.event.opens and edit[none, k] } for 3 but 5 Time, 2 steps expect 1
// 発売したチケット種別がある開催も、中止される。
run cancelAfterRelease { inv and some k: Released | cancel[k.event] } for 3 but 5 Time, 2 steps expect 1

// ==== 分割に、漏れと重なりが無い ====
check stagesOnce { inv implies all k: Registered {
  draft[k] or onSale[k] or stopped[k]
  not (draft[k] and onSale[k]) and not (draft[k] and stopped[k]) and not (onSale[k] and stopped[k]) } } for 3 but 5 Time, 1 steps expect 0

// ==== 不変条件は、始めに成り立ち、どの操作の後も成り立つ ====
check invAtStart { (no Registered and no Released and no saleFrom and no saleTo and no opens and no closes) implies inv } for 4 but 6 Time, 1 steps expect 0
check invKept { (inv and oneStep[none]) implies after inv } for 4 but 6 Time, 2 steps expect 0
check releasedStays { (inv and oneStep[none]) implies releasedKept } for 4 but 6 Time, 2 steps expect 0
check cancelStopsRelease { (inv and oneStep[none]) implies notReleasedAfterCancel } for 4 but 6 Time, 2 steps expect 0
check endStopsRelease { (inv and oneStep[none]) implies releasedBeforeEnd } for 4 but 6 Time, 2 steps expect 0
check organizerOnly { (inv and oneStep[none]) implies onlyByOrganizer } for 4 but 6 Time, 2 steps expect 0
