// 荷の行き先ごとに、往路と返送で数えるか（直した後）。
// 確かめる決まり：運賃の確定の業務知識「往路の数量」「返送の数量」。
//
// 捨てたもの：単価、何を数えるか、半額の計算。どの荷を数えるかが決まれば、残りは掛け算である。
// 約束の中身は、数えるものとして外から受け取るだけなので、置かない。
//
//   alloy exec -f -t none 荷の行き先と数量.als    → すべて期待どおり

abstract sig Fate {}
// 届いた／荷主側の都合で持ち帰った／当社の都合で届けられなかった
one sig Delivered, ReturnedByShipper, LostByUs extends Fate {}
sig Piece { fate: one Fate }
sig Trip { loaded: some Piece }

// 往路の数量：当社の都合で届けられなかった荷を除く。
fun outbound[t: Trip]: set Piece { t.loaded & fate.(Delivered + ReturnedByShipper) }
// 返送の数量：荷主側の都合で持ち帰った荷。
fun inbound[t: Trip]: set Piece { t.loaded & fate.ReturnedByShipper }

// 満たす結果2：荷主側の都合で持ち帰った便は、往路も返送も運賃が立つ。
assert roundTripIsPaid { all t: Trip | t.loaded.fate = ReturnedByShipper implies some outbound[t] and some inbound[t] }
// 満たす結果1：当社の都合で届かなかった荷は、どちらでも数えない。
assert ourFaultIsFree { all t: Trip, p: t.loaded | p.fate = LostByUs implies p not in outbound[t] + inbound[t] }
check roundTripIsPaid for 4 expect 0
check ourFaultIsFree for 4 expect 0

// 前件に届く例
run allReturned { some t: Trip | #t.loaded = 3 and t.loaded.fate = ReturnedByShipper } for 4 expect 1
run threeFatesInOneTrip { some t: Trip | t.loaded.fate = Fate } for 4 expect 1
