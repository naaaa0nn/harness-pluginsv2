// 変更を何度繰り返しても、残っている時間の値段が一つで、約束した時のまま変わらないか（直した後）。
// 確かめる決まりと、検査の名前：
//   状態不変条件1「約束した時間の値段は一つで、残っている間は変わらない」（変更と延長の業務知識）  onePrice、nothingOutside、keptWhileHeld
//   導出「変更した後の値段」（同上）                                                          fixedWhenJoined
//
// 30分を一つの Slot とする。中身（Terms）は番号の順に並び、最初が申込み、次からが、成立した変更である。
// roomPrice は、その申込みか変更を受け付けた時の、部屋の値段である。中身ごとに、貸す人が自由に変えていてよい。
// 捨てたもの：金額の大小、曜日と時間帯の区分、始まりと終わりが続いていること。飛び飛びの時間も許すので、実際より広い。
//
//   alloy exec -f -t none "変更を繰り返した後の値段.als"
open util/ordering[Terms] as order

sig Slot {}
sig Rate {}
sig Terms {
  slots: some Slot,
  roomPrice: Slot -> one Rate,
  price: Slot -> Rate
}

// 決まり：元の中身から続けて残る時間は、元の値段のままにする。新しく加わる時間は、受け付けた時の部屋の値段にする。
fact 変更した後の値段 {
  all t: Terms | let p = t.prev |
    t.price = ((t.slots & p.slots) <: p.price) + ((t.slots - p.slots) <: t.roomPrice)
}

// その時間が、t の中身まで途切れずに続いている間の、最初の中身。決まりの写しではなく、履歴だけから求める。
fun joined[s: Slot, t: Terms]: set Terms {
  { f: t.*(order/prev) | (all u: t.*(order/prev) & f.*(order/next) | s in u.slots) and (no f.(order/prev) or s not in f.(order/prev).slots) }
}

assert onePrice { all t: Terms | all s: t.slots | one t.price[s] }
assert nothingOutside { all t: Terms | t.price.Rate = t.slots }
assert keptWhileHeld { all t: Terms - order/first | all s: t.slots & t.prev.slots | t.price[s] = t.prev.price[s] }
assert fixedWhenJoined { all t: Terms | all s: t.slots | one joined[s, t] and t.price[s] = joined[s, t].roomPrice[s] }

check onePrice for 4 but 5 Terms, 3 Rate
check nothingOutside for 4 but 5 Terms, 3 Rate
check keptWhileHeld for 4 but 5 Terms, 3 Rate
check fixedWhenJoined for 4 but 5 Terms, 3 Rate

// 前件に届く例
// 値上げの後に延長し、一つの予約の中に、元の値段といまの値段が並ぶ。
run extendAfterRaise { some t: Terms - order/first | t.prev.slots in t.slots and #t.price[t.slots] = 2 } for 4 but 2 Terms, 3 Rate
// 減らした時間を、後の変更で戻し、前と違う値段になる。
run dropThenReturn { some s: Slot, a, b, c: Terms | b = a.(order/next) and c = b.(order/next) and s in a.slots - b.slots and s in c.slots and a.price[s] != c.price[s] } for 4 but 3 Terms, 3 Rate
// 部屋の値段が何度変わっても、残した時間の値段は動かない。
run keptThroughRaises { some s: Slot | (all t: Terms | s in t.slots) and #(Terms.roomPrice[s]) = 3 } for 4 but 4 Terms, 3 Rate
