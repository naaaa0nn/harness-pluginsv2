// 譲渡の申し出の二度送りで、決まりを一つずつ外したもの。step ごとに、直前の注釈の決まりに従わない。
module offer_resent_before {
  import offer_resent.* from "./譲渡の申し出の二度送り"

  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 依頼どおりになっている依頼を断る。
  // 破れる性質：sameAnswer
  action stepRefuseTwice = stepWith({ ...NOW, refuseTwice: true })
  // チケットの販売と譲渡の永続化「操作の競合」：何人かの操作が重なっても、先に成立した結果を見てから、後の答えを決める。
  // 依頼どおりになっているかを、先に読んだ答えで判断する。
  // 破れる性質：sameAnswer
  action stepByOldView = stepWith({ ...NOW, asRead: true })
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：譲渡の承諾では、保有上限枚数より先に、もう承諾したかを確かめる。
  // 譲渡の承諾で、保有上限枚数を先に確かめる。
  // 破れる性質：sameAnswer
  action stepLimitFirst = stepWith({ ...NOW, limitFirst: true })
  // チケット種別の永続化「再送への応答」：販売期間が終わった後や、開催を中止した後に届いても同じである。
  // 販売期間と中止を先に確かめる。
  // 破れる性質：sameAnswer
  action stepOnSaleFirst = stepWith({ ...NOW, onSaleFirst: true })
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：持ち主が依頼していて、そのチケットに、同じ譲渡の相手への、回答待ちの譲渡の申し出がある
  // 譲渡の相手が違う譲渡の申し出にも、もう譲渡を申し出ていると答える。
  // 破れる性質：saidOnlyWhenSo
  action stepAnyTaker = stepWith({ ...NOW, anyTaker: true })
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：取り下げた人がもう持ち主でなければ、同じ取下げが届いても断る。
  // 取り下げた人がもう持ち主でなくても、もう取り下げてあると答える。
  // 破れる性質：saidOnlyWhenSo
  action stepAnyGiver = stepWith({ ...NOW, anyGiver: true })
  // チケットの販売と譲渡の永続化「譲渡の再送への応答」：販売期間の終了か開催の中止の後は、回答待ちの譲渡の申し出が無いので、同じ譲渡の申し出が届いても断る。
  // 販売期間の終了か中止の後でも、答えの付いていない譲渡の申し出があれば、もう譲渡を申し出ていると答える。
  // 破れる性質：saidOnlyWhenSo
  action stepByRowOnly = stepWith({ ...NOW, byRowOnly: true })
  // チケットの販売と譲渡の業務知識「販売期間の終了」：どの譲渡の申し出も終わり、チケットの持ち主は、譲渡を申し出た人のまま替わらない。
  // チケットの販売と譲渡の業務知識「開催の中止による変化」：回答待ちの譲渡の申し出も、すべて終わる。
  // 回答が付いていなければ、販売期間の終了か中止の後でも、取下げと辞退を成立させる。
  // 破れる性質：refusedWhenNot
  action stepEndAfterStop = stepWith({ ...NOW, endAfterStop: true })
  // チケット種別の永続化「再送への応答」：依頼した人が今もその操作をできる立場にあり、望んだ結果がもう成り立っていれば、プロダクトは「依頼どおりになっている」と答え、前にある記録と時刻を変えない。
  // 再送への応答の表を、操作と性質の両方で同じように読み違え、もう成り立っている依頼を断る。
  // 破れる性質：resentAnswered
  action stepMisread = stepWith({ ...NOW, misread: Set("譲渡の承諾", "譲渡の申し出") })

  // 読み違いが操作と性質で同じだと、表を使う性質は、どれも違反にならない。
  run misreadTest = init.then(offered("購入者A", "譲渡の相手B")).then(answered("譲渡の承諾", "譲渡の相手B", 1))
    .then(read(1, "譲渡の承諾", "譲渡の相手B", 1, "")).then(confirm(1, { ...NOW, misread: Set("譲渡の承諾") }))
    .expect(s.answer == "断る" and sameAnswer and refusedWhenNot and acceptedWhenOk and not(resentAnswered))
  run withdrawnAfterStopTest = init.then(offered("購入者A", "譲渡の相手B")).then(stop).then(read(1, "譲渡の申し出の取下げ", "購入者A", 1, ""))
    .then(confirm(1, { ...NOW, endAfterStop: true })).expect(not(refusedWhenNot))
  run refusedThoughTakenTest = init.then(offered("購入者A", "譲渡の相手B")).then(answered("譲渡の承諾", "譲渡の相手B", 1))
    .then(read(1, "譲渡の承諾", "譲渡の相手B", 1, "")).then(confirm(1, { ...NOW, limitFirst: true })).expect(not(sameAnswer))
}
