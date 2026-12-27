// 払い方を直す間に、明細か槙野の答えで払い元が決まっても、立替への答えを取り違えないか。
// 確かめる決まりと、性質の名前：
//   業務知識「払い方を直す」 払い元が決まるまでは申請した人、決まった後は槙野が直す     rightPerson
//   業務知識「立替への答え」 答えは、いまの払い方と知らせから求めた答えと同じである     answerFits
//   業務知識「同じ支払いか、別の支払いかを答える」 確認待ちの明細にだけ答える          repliesToWaiting
//   業務知識「誰のお金か」 カードの明細が結び付いた支払いは「事業のお金」のままである   cardStaysBusiness
//
// どの操作も、読む一歩と、確定する一歩に分けた。拒まれたら、読み直してやり直せる。
// 捨てたもの：日付、金額、払い戻し。明細は一件で、立替と同じ日の同じ金額である。直すことは三回までとした。
//
//   quint verify "払い方を直すことと払い元の答え.qnt" --backend=tlc --invariants rightPerson answerFits cardStaysBusiness repliesToWaiting → 違反なし
//   quint test "払い方を直すことと払い元の答え.qnt" → 重なりが起きる例
module paid_with_and_payer {
  // どの決まりを当てるか。
  //   applicantFresh  申請した人が直す時、確定する時点の答えが「払い元が未定」であることを確かめる
  //   ownerFresh      槙野が直す時、確定する時点の答えが、見た答えと同じであることを確かめる
  //   ownerAnswerFresh 槙野が「同じ支払いか」に答える時、明細がまだ確認待ちであることを確かめる
  //   rejudges        払い方を直したら、同じ時に答えを求め直す
  //   cardWins        カードの明細が結び付いていれば、払い方にかかわらず「事業のお金」と答える
  type Rule = { applicantFresh: bool, ownerFresh: bool, ownerAnswerFresh: bool, rejudges: bool, cardWins: bool }
  pure val ALL: Rule = { applicantFresh: true, ownerFresh: true, ownerAnswerFresh: true, rejudges: true, cardWins: true }
  // method  領収書の払い方。own（自分のお金）| card（従業員用カード）
  // line    カードの明細。none（まだ無い）| waiting（確認待ち）| linked（同じ支払い）| other（別の支払い）
  // covered 明細が、払った日の2日後の分まで届いた
  type Facts = { method: str, line: str, covered: bool, answer: str }
  type Seen = { on: bool, f: Facts }
  // S 申請した人が払い方を直す。M 槙野が払い方を直す。Q 槙野が、同じ支払いかに答える
  pure val OPS: Set[str] = Set("S", "M", "Q")
  var f: Facts
  var seen: str -> Seen
  var fixes: int               // 直した回数（探索の上限のためだけに持つ）
  var wrongPerson: bool        // 直してよい人ではない人が直した（検査のためだけに持つ）
  var blind: bool              // 確認待ちでない明細に、答えが当たった（検査のためだけに持つ）

  pure def payer(r: Rule, x: Facts): str =
    if ((r.cardWins or x.method == "card") and x.line == "linked") "事業のお金"
    else if (x.method == "card") "事業のお金"
    else if (x.line == "waiting" or not(x.covered)) "払い元が未定"
    else "相良のお金"
  // 払い方が従業員用カードになれば、確認待ちの明細と食い違いが無くなり、同じ支払いに結び付く（「行き先」）。
  pure def rejudge(r: Rule, x: Facts): Facts = {
    val y = if (x.method == "card" and x.line == "waiting") { ...x, line: "linked" } else x
    { ...y, answer: payer(r, y) }
  }
  action init = all {
    f' = { method: "own", line: "none", covered: false, answer: "払い元が未定" },
    seen' = OPS.mapBy(_ => { on: false, f: { method: "own", line: "none", covered: false, answer: "" } }), fixes' = 0, wrongPerson' = false, blind' = false,
  }
  action begin(o: str): bool = all {
    not(seen.get(o).on),
    if (o == "S") f.answer == "払い元が未定" else if (o == "M") f.answer != "払い元が未定" else f.line == "waiting",
    seen' = seen.set(o, { on: true, f: f }), f' = f, fixes' = fixes, wrongPerson' = wrongPerson, blind' = blind,
  }
  action fix(r: Rule, o: str): bool = {
    val open = f.answer == "払い元が未定"
    val ok = if (o == "S") (not(r.applicantFresh) or open) else (not(r.ownerFresh) or f.answer == seen.get(o).f.answer)
    val fixed = { ...f, method: if (seen.get(o).f.method == "own") "card" else "own" }
    all {
      seen.get(o).on, fixes < 3, seen' = seen.set(o, { ...seen.get(o), on: false }),
      f' = if (not(ok)) f else if (r.rejudges) rejudge(r, fixed) else fixed,
      fixes' = if (ok) fixes + 1 else fixes,
      wrongPerson' = (wrongPerson or (ok and (if (o == "S") not(open) else open))), blind' = blind,
    }
  }
  action reply(r: Rule, same: bool): bool = {
    val ok = not(r.ownerAnswerFresh) or f.line == "waiting"
    all {
      seen.get("Q").on, seen' = seen.set("Q", { ...seen.get("Q"), on: false }), fixes' = fixes, wrongPerson' = wrongPerson, blind' = (blind or (ok and f.line != "waiting")),
      f' = if (ok) rejudge(r, { ...f, line: if (same) "linked" else "other" }) else f,
    }
  }
  // 明細が届く。利用があれば、届いた範囲と一緒に確定する。
  action statement(r: Rule, used: bool): bool = all {
    not(f.covered), f' = rejudge(r, { ...f, covered: true, line: if (used and f.line == "none") "waiting" else f.line }),
    seen' = seen, fixes' = fixes, wrongPerson' = wrongPerson, blind' = blind,
  }
  // 速報が範囲より先に届くか、確定だけが、範囲がそろった後に遅れて届く。
  action early(r: Rule): bool = all {
    f.line == "none", f' = rejudge(r, { ...f, line: "waiting" }), seen' = seen, fixes' = fixes, wrongPerson' = wrongPerson, blind' = blind,
  }
  action stutter = all { f' = f, seen' = seen, fixes' = fixes, wrongPerson' = wrongPerson, blind' = blind }
  action stepBy(r: Rule): bool = any {
    { nondet o = OPS.oneOf() begin(o) }, fix(r, "S"), fix(r, "M"),
    { nondet same = Set(true, false).oneOf() reply(r, same) },
    { nondet used = Set(true, false).oneOf() statement(r, used) }, early(r), stutter,
  }

  action step = stepBy(ALL)
  val rightPerson = not(wrongPerson)
  val repliesToWaiting = not(blind)
  val answerFits = f.answer == payer(ALL, f)
  val cardStaysBusiness = f.line == "linked" implies f.answer == "事業のお金"

  // 相良が直す間に、明細が届いて「相良のお金」と決まる。直さない。
  run decidedWhileFixingTest = init.then(begin("S")).then(statement(ALL, false)).then(fix(ALL, "S")).expect(f.method == "own" and f.answer == "相良のお金")
  // 決まったと見て槙野が直す間に、確定が遅れて届き、未定に戻る。直さない。
  run lateLineTest = init.then(statement(ALL, false)).then(begin("M")).then(early(ALL)).then(fix(ALL, "M")).expect(f.method == "own" and f.answer == "払い元が未定")
  // 相良が先に直せば、確認待ちの明細に結び付き、「事業のお金」になる。
  run fixedFirstTest = init.then(early(ALL)).then(begin("S")).then(fix(ALL, "S")).expect(f.line == "linked" and f.answer == "事業のお金")
  // 槙野が答える間に、相良が払い方を直して片付く。槙野の答えは要らない。
  run fixedWhileReplyingTest = init.then(early(ALL)).then(begin("Q")).then(begin("S")).then(fix(ALL, "S")).then(reply(ALL, false)).expect(f.line == "linked")
  // 結び付いた後に、槙野が払い方を「自分のお金」に直しても、「事業のお金」のままである。
  run cardWinsTest = init.then(early(ALL)).then(begin("S")).then(fix(ALL, "S")).then(begin("M")).then(fix(ALL, "M")).expect(f.method == "own" and f.answer == "事業のお金")
}
