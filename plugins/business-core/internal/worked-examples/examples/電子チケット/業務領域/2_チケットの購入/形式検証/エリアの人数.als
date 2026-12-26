// どんな種類の券があっても、エリアごと、日ごとに売った人数が、定員を超えないか（直した後）。
// 確かめる決まりと性質：
//   チケットの購入の業務知識「状態不変条件1」「買える枚数」「券を買う」、BDD-TICKET-PURCHASE-002、004 → neverMoreThanLimit
//
// 捨てたもの：本人と一人の枚数（「一人の枚数.als」で調べる）、購入の重なり（「購入の重なり.qnt」で調べる）。
// 一つの Place は、一つのエリアの、ある一日である。定員の無い Place は、人数を限らない。
//
//   alloy exec -f -t none エリアの人数.als
//     → すべて期待どおり。反例は無い。二か所に入れる券が売れる例と、二つの種類が同じエリアの人数を分け合って売り切り、次の求めを断る例がある。

open util/ordering[Request]

sig Place { people: lone Int }
sig Kind { places: some Place }
sig Request { kind: one Kind, quantity: one Int }
sig Sold in Request {}
fact { all p: Place | all n: p.people | n >= 1 and n <= 5 }
fact { all r: Request | r.quantity >= 1 and r.quantity <= 5 }

// ある求めより前に、その場所と日に入れるすべての種類で売れた枚数。
fun soldBefore[r: Request, p: Place]: Int { sum s: { s: Sold | lt[s, r] and p in s.kind.places } | s.quantity }

// 求めを一件ずつ受け、その種類で入れるどの場所と日でも、足して定員以下のときだけ売る。
pred sellOneByOne {
  all r: Request | r in Sold iff (all p: r.kind.places | all n: p.people | plus[soldBefore[r, p], r.quantity] <= n)
}

// 状態不変条件1：エリアごと、日ごとに売った人数は、定員以下である。
assert neverMoreThanLimit {
  sellOneByOne implies all p: Place | all n: p.people | (sum s: { s: Sold | p in s.kind.places } | s.quantity) <= n
}
check neverMoreThanLimit for 4 but 6 Int expect 0

// 前件に届く例：違う二つの種類で売り切り、二つの場所に入れる種類の、次の求めは断られる。
run sharedPlace {
  sellOneByOne and some p: Place, disj a, b: Sold, r: Request - Sold | a.kind != b.kind and p in a.kind.places & b.kind.places
    and #a.kind.places = 2 and plus[a.quantity, b.quantity] = p.people and lt[a, r] and lt[b, r] and r.kind = a.kind
} for 4 but 6 Int expect 1
// 前件に届く例：人数を限る二か所に入れる券が、二件続けて売れる。
run twoPlacesSold {
  sellOneByOne and some k: Kind | #k.places = 2 and (all p: k.places | some p.people) and #(kind.k & Sold) = 2
} for 4 but 6 Int expect 1
