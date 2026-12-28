// 同じ申込みの二度送りで、決まりの条件を一つずつ外したもの。
module same_application_before {
  import same_application.* from "./同じ申込みの二度送り"

  // 成立した購入があるかを、先に読んだ答えで判断する。
  // 破れる性質：onlyOnce、sameAnswer
  action stepByOldView = stepWith({ ...NOW, asRead: true })
  // 譲渡したチケットの購入を、成立した購入に数えない。
  // 破れる性質：onlyOnce
  action stepForgetGiven = stepWith({ ...NOW, forgetGiven: true })
  // 成立した購入があっても、販売期間中でなければ断る。
  // 破れる性質：sameAnswer
  action stepOnSaleFirst = stepWith({ ...NOW, onSaleFirst: true })
  // 一度目を断っていれば、送り直しも断る。
  // 破れる性質：acceptedWhenOk
  action stepKeepRefusal = stepWith({ ...NOW, keepRefusal: true })
  // 同じ人の購入があれば、別の申込みでも、成立したと答える。
  // 破れる性質：refusedWhenNot
  action stepByPerson = stepWith({ ...NOW, byPerson: true })

  // 保有上限枚数が2枚で、二度とも「まだ購入が無い」と読むと、二度購入できる。
  run boughtTwiceTest = begin(2).then(open).then(read(1)).then(read(2)).then(confirm(1, { ...NOW, asRead: true }))
    .then(confirm(2, { ...NOW, asRead: true })).expect(not(onlyOnce))
  // 保有上限枚数が1枚なら、購入できているのに断られる。
  run refusedThoughBoughtTest = begin(1).then(open).then(read(1)).then(read(2)).then(confirm(1, { ...NOW, asRead: true }))
    .then(confirm(2, { ...NOW, asRead: true })).expect(not(sameAnswer))
}
