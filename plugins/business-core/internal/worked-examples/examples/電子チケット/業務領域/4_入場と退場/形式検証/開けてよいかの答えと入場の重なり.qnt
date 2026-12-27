// 開けてよいかの答えが、入れている間に変わっても、通っていない入口から人を入れず、狂った人数計の数を引かないか。
// 決まり：入場と退場の業務知識の「開ける前に確かめてあること」「中の人数」「人を入れる」。
//   enteredOnlyPassed  入場を確定する時、端末と出口のいちばん新しい答えが「通った」である
//   countedEnough      一人めを入れた後に、人数計の答えが「通った」でない時があれば、端末の数が、中にいる人数より少なくならない
module opening_checks {
  pure val CAP = 2       // 定員
  pure val MOST = 4      // 数え直した後の、入場の件数と人数計の数の上限

  var gate: bool         // 端末と出口について、いちばん新しい答えが「通った」か。答えが無ければ「通っていない」
  var meter: bool        // 人数計について、いちばん新しい答えが「通った」か
  var opened: bool       // その日の一人めを入れたか
  var broken: bool       // 人数計が、本当に狂っているか
  var doubted: bool      // 一人めを入れた時から今までに、人数計の答えが「通った」でない時があったか
  var used: bool         // 人数計の数を、いま引くか
  var asked: int         // 「入れる」と読んで、まだ確定していない列の数
  var inside: int        // 本当に中にいる人数
  var base: int          // 数え直した人数
  var entries: int       // 数え直した後の、入場の件数
  var exits: int         // 数え直した後の、人数計の数
  var wrongEntry: bool   // 確定の時に、答えが「通った」でないのに入れたか

  action init = all { gate' = false, meter' = false, opened' = false, broken' = false, doubted' = false, used' = true, asked' = 0, inside' = 0, base' = 0, entries' = 0, exits' = 0, wrongEntry' = false }
  def count: int = base + entries - (if (used) exits else 0)

  // 窓口係が、端末と出口を確かめた結果を入れる。確かめ直すたびに、新しい答えになる。
  action gatePass = all { gate' = true, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry }
  action gateFail = all { gate' = false, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry }
  // 人数計が狂い、だれも出ていないのに数える。狂っていないかを見てから「通った」と入れる。
  action breakMeter = all { gate' = gate, meter' = meter, opened' = opened, broken' = true, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry }
  action overcount = all { broken, opened, exits < MOST, gate' = gate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits + 1, wrongEntry' = wrongEntry }
  action repair = all { gate' = gate, meter' = meter, opened' = opened, broken' = false, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry }
  action meterPass = all { not(broken), gate' = gate, meter' = true, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry }
  // 一人めを入れた後に「通らなかった」と入れば、その日は、人数計の数を引かない。
  action meterFail = all { gate' = gate, meter' = false, opened' = opened, broken' = broken, doubted' = (doubted or opened), used' = (used and not(opened)), asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry }
  // 列が読んで判定する。確定は、その後である。
  action ask = all { gate, count < CAP, asked < 2, gate' = gate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked + 1, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry }
  // 確定する時に、いちばん新しい答えと、中の人数を読み直す。一人めなら、人数計の答えも見る。
  action confirm = all { asked > 0, gate, count < CAP, entries < MOST, gate' = gate, meter' = meter, opened' = true, broken' = broken, doubted' = (doubted or not(meter)), used' = (used and meter), asked' = asked - 1, inside' = inside + 1, base' = base, entries' = entries + 1, exits' = exits, wrongEntry' = (wrongEntry or not(gate)) }
  action giveUp = all { asked > 0, gate' = gate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked - 1, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry }
  action leave = all { inside > 0, exits < MOST, gate' = gate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside - 1, base' = base, entries' = entries, exits' = exits + 1, wrongEntry' = wrongEntry }
  // 数え直した人数が入る。どう数えるかと、数えている間のことは、中の人数.qnt で確かめる。
  action recount = all { gate' = gate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = inside, entries' = 0, exits' = 0, wrongEntry' = wrongEntry }

  action step = any { gatePass, gateFail, breakMeter, overcount, repair, meterPass, meterFail, ask, confirm, giveUp, leave, recount }

  val enteredOnlyPassed = not(wrongEntry)
  val countedEnough = doubted implies inside <= count

  action enter: bool = ask.then(confirm)
  // 正常に終わった例：どれも通って開ける。定員まで入り、一人が出ると、次の一人が入る。
  run nextAfterLeaveTest = init.then(gatePass).then(meterPass).then(enter).then(enter).then(ask).fail()
  run nextAfterLeaveEntersTest = init.then(gatePass).then(meterPass).then(enter).then(enter).then(leave).then(enter).expect(inside == 2 and count == 2)
  // 場面に届いた例：一つの列が読んだ後に、「通らなかった」と入る。確定では入れない。
  run failedAfterReadingTest = init.then(gatePass).then(meterPass).then(ask).then(gateFail).then(confirm).fail()
  // 場面に届いた例：開ける前に通らず、直して通った。人数計を使う。
  run repairedBeforeOpeningTest = init.then(gatePass).then(meterFail).then(meterPass).then(enter).then(leave).expect(used and count == 0)
  // 場面に届いた例：入れている間に人数計が狂い、直した。その日は引かない。数え直せば、また入れられる。
  run repairedAfterOpeningTest = init.then(gatePass).then(meterPass).then(enter).then(enter).then(breakMeter).then(overcount).then(meterFail).then(repair).then(meterPass).then(leave).expect(count == 2 and inside == 1).then(recount).expect(count == 1).then(enter).expect(inside == 2)
}
