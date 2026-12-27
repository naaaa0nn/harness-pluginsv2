// 開けてよいかの答えと入場の重なり.qnt の決まりを、一つずつ変える。step… の名前が、変えた決まりを表す。
module opening_checks_before {
  pure val CAP = 2       // 定員
  pure val MOST = 4      // 数え直した後の、入場の件数と人数計の数の上限

  var gate: bool         // 端末と出口について、いちばん新しい答えが「通った」か。答えが無ければ「通っていない」
  var everGate: bool     // 端末と出口について、一度でも「通った」と入ったか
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
  var frozen: int        // 「通らなかった」と入った時までの、人数計の数

  action init = all { gate' = false, everGate' = false, meter' = false, opened' = false, broken' = false, doubted' = false, used' = true, asked' = 0, inside' = 0, base' = 0, entries' = 0, exits' = 0, wrongEntry' = false, frozen' = 0 }
  def count: int = base + entries - (if (used) exits else 0)

  // 窓口係が、端末と出口を確かめた結果を入れる。確かめ直すたびに、新しい答えになる。
  action gatePass = all { gate' = true, everGate' = true, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action gateFail = all { gate' = false, everGate' = everGate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  // 人数計が狂い、だれも出ていないのに数える。狂っていないかを見てから「通った」と入れる。
  action breakMeter = all { gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = true, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action overcount = all { broken, opened, exits < MOST, gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits + 1, wrongEntry' = wrongEntry, frozen' = frozen }
  action repair = all { gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = false, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action meterPass = all { not(broken), gate' = gate, everGate' = everGate, meter' = true, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action meterFail = all { gate' = gate, everGate' = everGate, meter' = false, opened' = opened, broken' = broken, doubted' = (doubted or opened), used' = (used and not(opened)), asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  // 列が読んで判定する。確定は、その後である。
  action ask = all { gate, count < CAP, asked < 2, gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked + 1, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action confirm = all { asked > 0, gate, count < CAP, entries < MOST, gate' = gate, everGate' = everGate, meter' = meter, opened' = true, broken' = broken, doubted' = (doubted or not(meter)), used' = (used and meter), asked' = asked - 1, inside' = inside + 1, base' = base, entries' = entries + 1, exits' = exits, wrongEntry' = (wrongEntry or not(gate)), frozen' = frozen }
  action giveUp = all { asked > 0, gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked - 1, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action leave = all { inside > 0, exits < MOST, gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside - 1, base' = base, entries' = entries, exits' = exits + 1, wrongEntry' = wrongEntry, frozen' = frozen }
  // 数え直した人数が入る。どう数えるかと、数えている間のことは、中の人数.qnt で確かめる。
  action recount = all { gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked, inside' = inside, base' = inside, entries' = 0, exits' = 0, wrongEntry' = wrongEntry, frozen' = 0 }

  // 今の決まりのまま。
  action stepAsAgreed = any { gatePass, gateFail, breakMeter, overcount, repair, meterPass, meterFail, ask, confirm, giveUp, leave, recount }

  // 確定する時に、答えを読み直さない。
  action confirmStale = all { asked > 0, count < CAP, entries < MOST, gate' = gate, everGate' = everGate, meter' = meter, opened' = true, broken' = broken, doubted' = (doubted or not(meter)), used' = (used and meter), asked' = asked - 1, inside' = inside + 1, base' = base, entries' = entries + 1, exits' = exits, wrongEntry' = (wrongEntry or not(gate)), frozen' = frozen }
  action stepStale = any { gatePass, gateFail, breakMeter, overcount, repair, meterPass, meterFail, ask, confirmStale, giveUp, leave, recount }

  // いちばん新しい答えでなく、一度でも「通った」と入ったかで決める。
  action askAny = all { everGate, count < CAP, asked < 2, gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked + 1, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action confirmAny = all { asked > 0, everGate, count < CAP, entries < MOST, gate' = gate, everGate' = everGate, meter' = meter, opened' = true, broken' = broken, doubted' = (doubted or not(meter)), used' = (used and meter), asked' = asked - 1, inside' = inside + 1, base' = base, entries' = entries + 1, exits' = exits, wrongEntry' = (wrongEntry or not(gate)), frozen' = frozen }
  action stepAnyPassed = any { gatePass, gateFail, breakMeter, overcount, repair, meterPass, meterFail, askAny, confirmAny, giveUp, leave, recount }

  // 「通らなかった」と入る前に数えた分は、引いたままにする。
  def countKept: int = base + entries - (if (used) exits else frozen)
  action meterFailKept = all { gate' = gate, everGate' = everGate, meter' = false, opened' = opened, broken' = broken, doubted' = (doubted or opened), used' = (used and not(opened)), asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = if (used) exits else frozen }
  action askKept = all { gate, countKept < CAP, asked < 2, gate' = gate, everGate' = everGate, meter' = meter, opened' = opened, broken' = broken, doubted' = doubted, used' = used, asked' = asked + 1, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action confirmKept = all { asked > 0, gate, countKept < CAP, entries < MOST, gate' = gate, everGate' = everGate, meter' = meter, opened' = true, broken' = broken, doubted' = (doubted or not(meter)), used' = (used and meter), asked' = asked - 1, inside' = inside + 1, base' = base, entries' = entries + 1, exits' = exits, wrongEntry' = (wrongEntry or not(gate)), frozen' = frozen }
  action stepKeepOld = any { gatePass, gateFail, breakMeter, overcount, repair, meterPass, meterFailKept, askKept, confirmKept, giveUp, leave, recount }

  // 直して「通った」と入れば、その日のうちに、また引く。
  action meterPassAgain = all { not(broken), gate' = gate, everGate' = everGate, meter' = true, opened' = opened, broken' = broken, doubted' = doubted, used' = true, asked' = asked, inside' = inside, base' = base, entries' = entries, exits' = exits, wrongEntry' = wrongEntry, frozen' = frozen }
  action stepUseAgain = any { gatePass, gateFail, breakMeter, overcount, repair, meterPassAgain, meterFail, ask, confirm, giveUp, leave, recount }

  // 一人めを入れた時の、人数計の答えを見ない。
  action confirmFirstUnseen = all { asked > 0, gate, count < CAP, entries < MOST, gate' = gate, everGate' = everGate, meter' = meter, opened' = true, broken' = broken, doubted' = (doubted or not(meter)), used' = used, asked' = asked - 1, inside' = inside + 1, base' = base, entries' = entries + 1, exits' = exits, wrongEntry' = (wrongEntry or not(gate)), frozen' = frozen }
  action stepFirstUnseen = any { gatePass, gateFail, breakMeter, overcount, repair, meterPass, meterFail, ask, confirmFirstUnseen, giveUp, leave, recount }

  val enteredOnlyPassed = not(wrongEntry)
  val countedEnough = doubted implies inside <= count
  val countedEnoughKept = doubted implies inside <= countKept
}
