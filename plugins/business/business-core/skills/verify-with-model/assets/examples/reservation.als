// 予約の一生：仮押さえ → 確定 → 取消。一つの枠に確定は一件まで。
abstract sig Status {}
one sig Held, Confirmed, Cancelled extends Status {}

sig Slot {}
sig Reservation {
  slot: one Slot,
  var status: one Status
}

// 初期状態：どの予約も仮押さえ
pred init { all r: Reservation | r.status = Held }

// 確定：仮押さえで、同じ枠にほかの確定済みが無いときだけ。r の状態だけを変える
pred confirm[r: Reservation] {
  r.status = Held
  no o: Reservation - r | o.slot = r.slot and o.status = Confirmed
  status' = status ++ r -> Confirmed
}

// 取消：仮押さえか確定済みのときだけ。r の状態だけを変える
pred cancel[r: Reservation] {
  r.status in Held + Confirmed
  status' = status ++ r -> Cancelled
}

// 足踏み：どの var も変わらない
pred stutter { status' = status }

fact traces { init and always (stutter or some r: Reservation | confirm[r] or cancel[r]) }

// 満たす結果：同じ枠に確定済みの予約は一件まで
assert OneConfirmedPerSlot { always all s: Slot | lone (status.Confirmed & slot.s) }
// 満たす結果：取消した予約は戻らない
assert CancelledIsFinal { always all r: Reservation | r.status = Cancelled implies always r.status = Cancelled }

// 空振りの確認：同じ枠に二件の予約があり、そのうち一件が確定まで進む
run sameSlotConfirmReachable {
  some disj a, b: Reservation | a.slot = b.slot and eventually confirm[a]
} for 3 but 1..8 steps expect 1
// 取消も実際に起きる
run cancelReachable { eventually some r: Reservation | cancel[r] } for 3 but 1..8 steps expect 1

// どの予約の状態も、その予約への確定か取消でしか変わらない（フレーム条件の書き忘れを見つける）
check statusChangesOnlyByActions {
  always all r: Reservation | r.status' != r.status implies (confirm[r] or cancel[r])
} for 3 but 1..8 steps expect 0

check OneConfirmedPerSlot for 3 but 1..8 steps expect 0
check CancelledIsFinal for 3 but 1..8 steps expect 0
