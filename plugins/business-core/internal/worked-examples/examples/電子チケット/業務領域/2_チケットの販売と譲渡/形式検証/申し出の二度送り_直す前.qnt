// 申し出の二度送りで、決まりの条件を一つずつ外したもの。
module offer_resent_before {
  import offer_resent.* from "./申し出の二度送り"

  // もう望んだ結果になっている依頼を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, refuseTwice: true })
  // もうそうなっているかを、先に読んだ答えで判断する。
  // 破れる性質：sameAnswer
  action stepByOldView = stepWith({ ...NOW, asRead: true })
  // 受け取りで、一人の上限を先に確かめる。
  // 破れる性質：sameAnswer
  action stepLimitFirst = stepWith({ ...NOW, limitFirst: true })
  // 販売期間と中止を先に確かめる。
  // 破れる性質：sameAnswer
  action stepOnSaleFirst = stepWith({ ...NOW, onSaleFirst: true })
  // 相手が違う申し出にも、もう申し出ていると答える。
  // 破れる性質：saidOnlyWhenSo
  action stepAnyTaker = stepWith({ ...NOW, anyTaker: true })

  run refusedThoughTakenTest = init.then(offered("購入者A", "利用者B")).then(answered("受け取り", "利用者B", 1))
    .then(read(1, "受け取り", "利用者B", 1, "")).then(confirm(1, { ...NOW, limitFirst: true })).expect(not(sameAnswer))
}
