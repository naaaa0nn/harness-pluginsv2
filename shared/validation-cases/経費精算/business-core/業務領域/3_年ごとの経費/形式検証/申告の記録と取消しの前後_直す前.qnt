// 申告の記録と取消しの前後から、決まりを一つずつ外したもの。step と計算ごとに、直前の注釈の決まりに従わない。
module filing_and_cancel_before {
  import filing_and_cancel.* from "./申告の記録と取消しの前後"

  // 年ごとの経費の業務知識「申告の記録の条件」：申告を記録できるのは、事業主だけである。
  // 事業主でない人の記録も残す。
  // 破れる性質：onlyByBoss
  action stepByOther = plan("byOther")

  // 年ごとの経費の業務知識「申告の記録の条件」：その年が終わっている
  // 終わっていない年の申告も記録する。
  // 破れる性質：yearIsOver
  action stepOpenYear = plan("openYear")

  // 年ごとの経費の業務知識「申告の記録の条件」：内訳の立替が、どれも、その年の経費に入っているか、入っていたことがある
  // その年の経費に入ったことの無い立替も、内訳に入れさせる。その立替は、取消し理由の無い、減った立替になる。
  // 破れる性質：itemsBelong、reasonExists
  action stepAnyClaim = plan("anyClaim")

  // 年ごとの経費の業務知識「申告の記録の条件」：内訳の立替が、どれも、その年の経費に入っているか、入っていたことがある
  // 今の年の経費に入っている立替しか、内訳に入れさせない。
  // 破れる性質：refusedOnlyWhenUnmet
  action stepOnlyCurrent = plan("onlyCurrent")

  // 年ごとの経費の業務知識「申告の記録の条件」：合計が、内訳の立替の支払額を足した額と同じである。内訳が無ければ、合計は0円である
  // 内訳の立替の支払額を足した額と違う合計も記録する。違った分だけ、差額も理由の立替と合わなくなる。
  // 破れる性質：totalIsSum、gapExplained
  action stepAnyTotal = plan("anyTotal")

  // 年ごとの経費の業務知識「申告の記録」：申告に使った立替が一件も無い年も、事業主は、内訳なし、合計0円の申告を記録できる。
  // 内訳の無い申告を断る。
  // 破れる性質：refusedOnlyWhenUnmet
  action stepRefuseEmpty = plan("refuseEmpty")

  // 年ごとの経費の永続化「操作の競合」：同じ年の申告を同時に記録したら、一つずつ順に確定する。後のほうは、先のほうの結果を見て、もう一度確かめる。
  // 年ごとの経費の業務知識「申告の記録の条件」：その年の申告を、まだ記録していない
  // 申告の記録があるかを、先に読んだ答えで決める。
  // 破れる性質：oneFiling
  action stepAsRead = plan("asRead")

  // 年ごとの経費の業務知識「申告の記録」：申告してから記録するまでの間に年の経費が変わっても、事業主は、変わった後の年の経費ではなく、申告に使った合計と内訳を記録する。
  // 申告の内訳ではなく、記録する時の年の経費の内訳を残す。
  // 破れる性質：filedAsSent
  action stepRecordNow = plan("recordNow")

  // 操作は、今の決まりのままにする。次の六つは、数え方と、申告との差の求め方の決まりだけを変える。
  // 破れる性質：countedAfterClosing、countedByApproval、changeShownUnlessZero、gapReversed、gapZeroWhenBoth、gapWithoutFiling
  action stepAsAgreed = plan("")

  // 年ごとの経費の業務知識「常に成り立つ条件」：事業主が承認していて取り消していない立替は、支払年の経費にだけ、一度数える。
  // 年ごとの経費の業務知識「年末に払った分の扱い」：前の年の経費を、年末で締め切ることはしない。
  // 年末で締め切り、遅れて承認した立替を数えない。
  // 破れる性質：countedAfterClosing
  val countedAfterClosing = countedOnce("closeYear")

  // 年ごとの経費の業務知識「常に成り立つ条件」：事業主が承認していて取り消していない立替は、支払年の経費にだけ、一度数える。
  // 年ごとの経費の業務知識「立替を数える年」：立替をどの年の経費に数えるかは、支払日だけで決まる。
  // 承認日の年に数える。
  // 破れる性質：countedByApproval
  val countedByApproval = countedOnce("byApproval")

  // 年ごとの経費の業務知識「常に成り立つ条件」：申告の記録がある年は、申告の内訳と今の年の経費の内訳の違いを、すべて申告との差に含める。
  // 年ごとの経費の業務知識「申告との差」：差額が0円でも、申告の内訳と年の経費の内訳が違えば、増えた立替と減った立替が申告との差に含まれる。
  // 差額が0円なら、増えた立替と減った立替を申告との差に含めない。
  // 破れる性質：changeShownUnlessZero
  val changeShownUnlessZero = changeShown("hideZero")

  // 年ごとの経費の業務知識「申告との差の計算」：差額は、今の年の経費から、申告の合計を引いて出す。
  // 申告の合計から、今の年の経費を引く。
  // 破れる性質：gapReversed
  val gapReversed = explained("reversed")

  // 年ごとの経費の業務知識「申告との差の計算」：差額は、今の年の経費から、申告の合計を引いて出す。
  // 増えた立替と減った立替が両方あれば、額が違っても、差額を0円にする。
  // 破れる性質：gapZeroWhenBoth
  val gapZeroWhenBoth = explained("zeroWhenBoth")

  // 年ごとの経費の業務知識「申告との差の計算」：申告を記録していない年は、比べる相手が無いので、申告との差を出さない。合計0円の申告を記録した年は、申告の記録があるので、申告との差を出す。
  // 申告を記録していない年を、合計0円で申告した年と同じに扱う。
  // 破れる性質：gapWithoutFiling
  val gapWithoutFiling = gapOnlyWhenFiled("withoutFiling")

  // 立替の申請と承認の永続化「再送への応答」：依頼した人が望んだ結果がもう成り立っていれば、プロダクトは「もうそうなっている」と答える。
  // もう記録してある申告を、断ったと答える。
  // 破れる性質：sameRequestAnswered
  action stepRefuseAgain = plan("refuseAgain")

  // 年ごとの経費の永続化「操作の競合」：同じとみなすのは、年、合計、内訳のすべてが同じ記録である。
  // 合計か内訳が違う申告も、同じ記録とみなす。
  // 破れる性質：alreadyOnlyWhenTrue
  action stepSameForAnyItems = plan("sameForAnyItems")
}
