// 日額の登録と荷物の預け入れをどう組み合わせても、預けた日の日額が一つに決まり、後から変わらないかを調べる。
// 検証する資料：荷物の預かりの業務知識。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 省いたこと：引渡し（日額を選ぶ時に使わない）、日数を掛ける計算と、一つの値だけで決まる断る理由（テストで確かめる）。
module daily_rate
open util/ordering[Day] as days      // 日はちょうど指定した数だけ並ぶ。ほかは「以下」の数で試す

sig Day {}
sig Amount {}
sig Rate { amount: one Amount, from: one Day }        // 登録しようとする日額と、その開始日
sig Custody { var keptOn: lone Day }                  // 預かり。預けた日がまだ無ければ、預ける前である
var sig Registered in Rate {}                         // 今、登録されている日額
var one sig Today in Day {}
abstract sig Answer {}
one sig Accepted, Refused extends Answer {}
one sig Reply { var given: lone Answer }               // 日額の登録への答え

// 外す決まり。一つも外さないのが、今の決まりである。
abstract sig Guard {}
one sig OpeningRate, FromTomorrow, ReplaceSameDay, PickLatest extends Guard {}
// 境目をずらす変異。外すと「翌日以降」が「当日以降」になる。
one sig ExcludeToday extends Guard {}
one sig Removed { off: set Guard }
pred applies[g: Guard] { g not in Removed.off }

// 荷物の預かりの業務知識「日額の適用」：開始日が預けた日か、それより前の日額のうち、開始日がいちばん新しいものである。
fun rateOf[d: Day]: set Rate {
  { r: Registered | lte[r.from, d]
    and (applies[PickLatest] implies no s: Registered | lte[s.from, d] and gt[s.from, r.from]) }
}

// ---- 操作。事前条件、変えるもの、変えないものの順に書く ----
pred register[r: Rate] {
  r not in Registered
  // 荷物の預かりの業務知識「日額の適用」：開始日が、登録する日の翌日以降である
  (applies[FromTomorrow] implies gt[r.from, Today] or (r.from = Today and not applies[ExcludeToday])) implies {
    // 荷物の預かりの業務知識「日額の適用」：開始日が同じ日額がもうあれば、新しい金額に置き換わる。
    Registered' = r + (applies[ReplaceSameDay] implies Registered - from.(r.from) else Registered)
    Reply.given' = Accepted
  } else {
    Registered' = Registered                          // 断られたら、前の日額が残る
    Reply.given' = Refused
  }
  keptOn' = keptOn and Today' = Today
}
pred keep[c: Custody] {
  no c.keptOn
  keptOn' = keptOn + c -> Today
  Registered' = Registered and Today' = Today and given' = given
}
pred nextDay {
  some Today.next
  Today' = Today.next
  Registered' = Registered and keptOn' = keptOn and given' = given
}
pred stutter { Registered' = Registered and keptOn' = keptOn and Today' = Today and given' = given }

fact traces {
  Today = first and no keptOn and no given
  // 荷物の預かりの業務知識「日額の適用」：係が、店を開く前に登録する
  // 開始日の初めの値は、店を開く日である。
  applies[OpeningRate] implies (one Registered and Registered.from = first) else no Registered
  always (stutter or nextDay or (some r: Rate | register[r]) or (some c: Custody | keep[c]))
}

// ---- 確かめる性質。操作の条件を使わず、決まりの文から書く ----
// 荷物の預かりの業務知識「料金の計算」：預けた日の日額に、日数を掛ける。
// 日額が無いか二つあれば、料金が決まらない。
pred oneRate { always all c: Custody | some c.keptOn implies one rateOf[c.keptOn] }
// 荷物の預かりの業務知識「常に成り立つ条件」：預けた日の日額は、預けた後に変わらない。
pred rateKept { always all c: Custody | some c.keptOn implies always rateOf[c.keptOn].amount = (rateOf[c.keptOn].amount)' }
// 荷物の預かりの業務知識「日額の適用」：係は、店を開いた後も、次の条件を満たす日額を登録できる。
// 登録できない日額は断り、何も変えない。登録しても、開始日が違う日額は残る。
pred replyAsDecided {
  always all r: Rate | register[r] implies {
    r.from in nexts[Today] implies (Reply.given' = Accepted and r in Registered')
      else (Reply.given' = Refused and Registered' = Registered)
    all s: Registered | s.from != r.from implies s in Registered'
  }
}

// 今の決まりでは、違反が無い。
check asDecided { no Removed.off implies (oneRate and rateKept and replyAsDecided) } for 4 but 6 steps expect 0
// 決まりを一つ外すと、狙った性質が破れる。
check offOpeningRate    { Removed.off = OpeningRate implies oneRate } for 4 but 6 steps expect 1
check offFromTomorrow   { Removed.off = FromTomorrow implies rateKept } for 4 but 6 steps expect 1
check offReplaceSameDay { Removed.off = ReplaceSameDay implies oneRate } for 4 but 6 steps expect 1
check offPickLatest     { Removed.off = PickLatest implies oneRate } for 4 but 6 steps expect 1
// 境目を一日ずらすと、狙った性質が破れる。
check shiftToToday      { Removed.off = ExcludeToday implies rateKept } for 4 but 6 steps expect 1

// ---- 場面があることを確かめる。無ければ、上の「違反が無い」は何も調べていない ----
// 日額が変わった後も、前に預けた荷物は前の日額、後に預けた荷物は新しい日額になる。
run raisedWhileKept {
  no Removed.off
  some disj c, d: Custody | eventually (some c.keptOn and gt[d.keptOn, c.keptOn]
    and one rateOf[c.keptOn] and one rateOf[d.keptOn] and rateOf[c.keptOn].amount != rateOf[d.keptOn].amount)
} for 4 but 6 steps expect 1
// 荷物を預かっている間に、まだ始まっていない日額 r が、別の金額の s に置き換わる。
// 前に預けた荷物は前の日額 p のままで、s の開始日に預けた荷物は s になる。
run replacedWhileKept {
  no Removed.off
  some disj c, d: Custody, disj p, r, s: Rate | r.from = s.from and s.amount not in (p + r).amount
    and eventually (some c.keptOn and rateOf[c.keptOn] = p and r in Registered and register[s] and Reply.given' = Accepted
      and eventually (d.keptOn = s.from and rateOf[d.keptOn] = s and rateOf[c.keptOn] = p))
} for 4 but 6 steps expect 1
// 今日を開始日とする日額は断られ、前の日額が残る。
run refusedForToday {
  no Removed.off
  some r: Rate | eventually (r.from = Today and register[r] and Reply.given' = Refused and Registered' = Registered)
} for 4 but 6 steps expect 1
