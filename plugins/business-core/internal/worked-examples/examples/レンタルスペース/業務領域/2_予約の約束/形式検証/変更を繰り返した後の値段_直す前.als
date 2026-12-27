// 変更した後の値段を、別の決まりで求めると、約束した値段がどう変わるか。
// 登場するものと検査の意味は「変更を繰り返した後の値段.als」と同じである。違うのは、値段の求め方だけである。
//
//   alloy exec -f -t none "変更を繰り返した後の値段_直す前.als"
open util/ordering[Terms] as order

sig Slot {}
sig Rate {}
sig Terms {
  slots: some Slot,
  roomPrice: Slot -> one Rate,
  price: Slot -> Rate
}

// 変更のたびに、全部の時間を、受け付けた時の部屋の値段で計算し直す。
pred recalculateAll { all t: Terms | t.price = t.slots <: t.roomPrice }
// 前に一度でも約束した値段があれば、途中で手放していても、その値段を使う。
pred everPromised {
  all t: Terms | t.price = { s: t.slots, r: Rate | some t.^(order/prev).price[s] => r in t.^(order/prev).price[s] else r = t.roomPrice[s] }
}
// 残る時間に元の値段を残したまま、いまの値段も加える。加わる時間だけを分けない。
pred addWithoutSplit { all t: Terms | t.price = ((t.slots & t.prev.slots) <: t.prev.price) + (t.slots <: t.roomPrice) }
// 手放した時間の値段を、消さずに残す。
pred keepDropped { all t: Terms | t.price = t.prev.price + ((t.slots - t.prev.price.Rate) <: t.roomPrice) }

// その時間が、t の中身まで途切れずに続いている間の、最初の中身。決まりの写しではなく、履歴だけから求める。
fun joined[s: Slot, t: Terms]: set Terms {
  { f: t.*(order/prev) | (all u: t.*(order/prev) & f.*(order/next) | s in u.slots) and (no f.(order/prev) or s not in f.(order/prev).slots) }
}

pred onePrice { all t: Terms | all s: t.slots | one t.price[s] }
pred nothingOutside { all t: Terms | t.price.Rate = t.slots }
pred keptWhileHeld { all t: Terms - order/first | all s: t.slots & t.prev.slots | t.price[s] = t.prev.price[s] }
pred fixedWhenJoined { all t: Terms | all s: t.slots | one joined[s, t] and t.price[s] = joined[s, t].roomPrice[s] }

check recalculateAll_keptWhileHeld { recalculateAll => keptWhileHeld } for 4 but 5 Terms, 3 Rate
check recalculateAll_fixedWhenJoined { recalculateAll => fixedWhenJoined } for 4 but 5 Terms, 3 Rate
check everPromised_fixedWhenJoined { everPromised => fixedWhenJoined } for 4 but 5 Terms, 3 Rate
check addWithoutSplit_onePrice { addWithoutSplit => onePrice } for 4 but 5 Terms, 3 Rate
check keepDropped_nothingOutside { keepDropped => nothingOutside } for 4 but 5 Terms, 3 Rate
