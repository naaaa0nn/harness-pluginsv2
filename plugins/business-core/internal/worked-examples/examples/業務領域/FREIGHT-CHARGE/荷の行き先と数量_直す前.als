// 荷の行き先ごとに、往路と返送で数えるか（直す前）。
// 確かめる決まり：運賃の確定の業務知識「往路の数量」「返送の数量」。
// 「直した後」との違いは、outbound が届いた荷だけを数えることだけである。
//
//   alloy exec -f -t none 荷の行き先と数量_直す前.als
//     → roundTripIsPaid に反例が出る。全部を持ち帰った便で、往路の運賃が 0 円になる。

abstract sig Fate {}
one sig Delivered, ReturnedByShipper, LostByUs extends Fate {}
sig Piece { fate: one Fate }
sig Trip { loaded: some Piece }

fun outbound[t: Trip]: set Piece { t.loaded & fate.Delivered }
fun inbound[t: Trip]: set Piece { t.loaded & fate.ReturnedByShipper }

// 満たす結果2：荷主側の都合で持ち帰った便は、往路も返送も運賃が立つ。
assert roundTripIsPaid { all t: Trip | t.loaded.fate = ReturnedByShipper implies some outbound[t] and some inbound[t] }
// 満たす結果1：当社の都合で届かなかった荷は、どちらでも数えない。
assert ourFaultIsFree { all t: Trip, p: t.loaded | p.fate = LostByUs implies p not in outbound[t] + inbound[t] }
check roundTripIsPaid for 4 expect 1
check ourFaultIsFree for 4 expect 0
