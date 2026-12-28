// 同じ申込みの二度送りで、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module same_application_before {
  import same_application.* from "./同じ申込みの二度送り"

  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：同じ購入者の同じ申込みから、まだ購入が成立していない。
  // 成立した購入があるかを、先に読んだ答えで判断する。
  // 破れる性質：onlyOnce、sameAnswer
  action stepByOldView = stepWith({ ...NOW, asRead: true })
  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：販売期間が終わった後、開催が中止された後、購入したチケットを譲渡した後に送り直しても、同じ答えを返す。
  // 譲渡したチケットの購入を、成立した購入に数えない。
  // 破れる性質：onlyOnce
  action stepForgetGiven = stepWith({ ...NOW, forgetGiven: true })
  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：販売期間が終わった後、開催が中止された後、購入したチケットを譲渡した後に送り直しても、同じ答えを返す。
  // 成立した購入があっても、販売期間中でなければ断る。
  // 破れる性質：sameAnswer
  action stepOnSaleFirst = stepWith({ ...NOW, onSaleFirst: true })
  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：このときは、送り直した時の事実で改めて決める。
  // 一度目を断っていれば、送り直しも断る。
  // 破れる性質：acceptedWhenOk
  action stepKeepRefusal = stepWith({ ...NOW, keepRefusal: true })
  // チケットの販売と譲渡の永続化「業務制約: 同じ申込みを、二度成立させない」：同じ購入者の、別の申込み。
  // 上の文は、拒まないことの一つである。同じ人の購入があれば、別の申込みでも、成立したと答える。
  // 破れる性質：refusedWhenNot
  action stepByPerson = stepWith({ ...NOW, byPerson: true })

  // チケットの販売と譲渡の業務知識「販売期間の開始」：プロダクトは、販売期間の開始時刻より前に受けた購入の申込みを、答えを決める時点が開始時刻以降でも断る。
  // 申込みを受けた時刻を見ず、答えを決める時に販売期間中なら売る。
  // 破れる性質：refusedWhenNot
  action stepIgnoreReceived = stepWith({ ...NOW, ignoreReceived: true })

  run soldBeforeStartTest = begin(1).then(read(1)).then(open).then(confirm(1, { ...NOW, ignoreReceived: true })).expect(not(refusedWhenNot))
  // 保有上限枚数が2枚で、二度とも「まだ購入が無い」と読むと、二度購入できる。
  run boughtTwiceTest = begin(2).then(open).then(read(1)).then(read(2)).then(confirm(1, { ...NOW, asRead: true }))
    .then(confirm(2, { ...NOW, asRead: true })).expect(not(onlyOnce))
  // 保有上限枚数が1枚なら、購入できているのに断られる。
  run refusedThoughBoughtTest = begin(1).then(open).then(read(1)).then(read(2)).then(confirm(1, { ...NOW, asRead: true }))
    .then(confirm(2, { ...NOW, asRead: true })).expect(not(sameAnswer))
}
