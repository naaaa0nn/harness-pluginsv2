// 二人の係の記録が重なっても、再送されても、棚と預かりの記録が食い違わず、記録した引渡し日が変わらないかを調べる。
// 検証する資料：荷物の預かりの業務知識、荷物の預かりの永続化。注釈は、資料名「節の見出し」：決まりの文、の順に書く。
// 省いたこと：料金（どの記録を受けるかを変えない）、一つの値だけで決まる断る理由（テストで確かめる）。
module shelf {
  // 外す決まり。Set() が、今の決まりである。
  type Guard = RecheckShelf | FreeOnReturn | CheckRequest | RecheckKept
  // 預け入れは、見る、確定する、の二歩で行う。見た時の答え sawFree を、確定するまで持つ。
  // Rechecked は、確かめ直すことと残すことを分けた変異（stepSplit）だけが使う。
  type Keeping = New | Looked({ shelf: str, sawFree: bool }) | Rechecked({ shelf: str, sawFree: bool }) | Kept(str) | Returned({ shelf: str, day: int }) | Refused | Earlier
  type Handover = Idle | Opened({ id: int, day: int, sawKept: bool }) | Recorded | Rejected
  pure val guards = Set(RecheckShelf, FreeOnReturn, CheckRequest, RecheckKept)
  pure val ids = Set(1, 2, 3)          // 届いた預け入れ。3 は、1 の再送である
  pure def request(id: int): int = if (id == 3) 1 else id
  pure val clerks = Set(1, 2)          // 引渡しを記録する係

  var off: Set[Guard]
  var keeping: int -> Keeping
  var handover: int -> Handover
  var firstDay: int -> int             // 検査用。最初に記録した引渡し日。0 は、まだ無い
  var wrongReply: bool                 // 検査用。資料が決めた答えと違う答えを、係に返したことがあるか

  def isKept(id: int): bool = match keeping.get(id) { | Kept(_) => true | _ => false }
  // 成立した預かりの棚。成立していなければ、空の文字列。
  def shelfOf(id: int): str = match keeping.get(id) { | Kept(s) => s | Returned(r) => r.shelf | _ => "" }
  // 荷物の預かりの業務知識「概念のパターン」：引渡し済みになると、棚が空く。
  def free(shelf: str): bool = ids.forall(o => shelfOf(o) != shelf or (not(isKept(o)) and not(FreeOnReturn.in(off))))
  def earlier(id: int): Set[int] = ids.filter(o => o != id and request(o) == request(id) and shelfOf(o) != "")

  // ---- 資料が決めた答え。操作の式を使わず、決まりの文から書き、操作が返した答えと比べる ----
  def putOn(id: int, shelf: str): bool = keeping.get(id) == Kept(shelf) or Set(3, 4).exists(d => keeping.get(id) == Returned({ shelf: shelf, day: d }))
  def keepReply(id: int, shelf: str): Keeping = {
    val same = ids.filter(o => request(o) == request(id))
    // 荷物の預かりの永続化「保存の保証」：引渡しの後でも、一度目の預かりを返す。棚が違えば断る。
    if (same.exists(o => putOn(o, shelf))) Earlier
    else if (same.exists(o => putOn(o, "棚A") or putOn(o, "棚B"))) Refused
    // 荷物の預かりの永続化「保存の保証」：一度目を断っていれば、再送された時の棚の空きで決める。
    else if (ids.exists(o => keeping.get(o) == Kept(shelf))) Refused else Kept(shelf)
  }
  // 引渡しを記録したと返すなら真、断るなら偽。
  // 荷物の預かりの永続化「操作の競合」：引渡し日が同じなら記録済みと返し、違えば断る
  def returnReply(id: int, day: int): bool = if (firstDay.get(id) == 0) isKept(id) else firstDay.get(id) == day

  action start(removed: Set[Guard]): bool = all {
    off' = removed, keeping' = ids.mapBy(_ => New), handover' = clerks.mapBy(_ => Idle),
    firstDay' = ids.mapBy(_ => 0), wrongReply' = false,
  }
  action init = { nondet removed = guards.powerset().oneOf() start(removed) }
  action look(id: int, shelf: str): bool = all {
    keeping.get(id) == New, keeping' = keeping.set(id, Looked({ shelf: shelf, sawFree: free(shelf) })),
    off' = off, handover' = handover, firstDay' = firstDay, wrongReply' = wrongReply,
  }
  // 渡された棚の空き isFree で、預かりを残すか断るかを決める。
  action settle(id: int, x: { shelf: str, sawFree: bool }, isFree: bool): bool = {
    // 荷物の預かりの業務知識「荷物の預け入れ」：選んだ棚に、預かり中の荷物が無い
    val answer = if (isFree) Kept(x.shelf) else Refused
    // 荷物の預かりの永続化「保存の保証」：引渡しの後でも、一度目の預かりを返す。棚が違えば断る。
    val result = if (earlier(id) == Set() or CheckRequest.in(off)) answer
      else if (earlier(id).exists(o => shelfOf(o) == x.shelf)) Earlier else Refused
    all {
      keeping' = keeping.set(id, result), wrongReply' = (wrongReply or result != keepReply(id, x.shelf)),
      off' = off, handover' = handover, firstDay' = firstDay,
    }
  }
  // 確かめ直すことと残すことを、一つの遷移で行う。
  action keep(id: int): bool = match keeping.get(id) {
    | Looked(x) => settle(id, x, if (RecheckShelf.in(off)) x.sawFree else free(x.shelf))
    | _ => all { false, stutter }
  }
  // 変異：確かめ直すことと残すことを、二つの遷移に分ける。間に、別の係の記録が入る。
  action recheck(id: int): bool = match keeping.get(id) {
    | Looked(x) => all {
        keeping' = keeping.set(id, Rechecked({ shelf: x.shelf, sawFree: free(x.shelf) })),
        off' = off, handover' = handover, firstDay' = firstDay, wrongReply' = wrongReply,
      }
    | _ => all { false, stutter }
  }
  action keepAfterRecheck(id: int): bool = match keeping.get(id) {
    | Rechecked(x) => settle(id, x, x.sawFree)
    | _ => all { false, stutter }
  }
  action open(clerk: int, id: int, day: int): bool = all {
    handover.get(clerk) == Idle, handover' = handover.set(clerk, Opened({ id: id, day: day, sawKept: isKept(id) })),
    off' = off, keeping' = keeping, firstDay' = firstDay, wrongReply' = wrongReply,
  }
  action giveBack(clerk: int): bool = match handover.get(clerk) {
    | Opened(x) =>
        // 荷物の預かりの業務知識「荷物の引渡し」：預かりが、預かり中である
        val accept = if (RecheckKept.in(off)) x.sawKept else isKept(x.id)
        // 荷物の預かりの永続化「操作の競合」：引渡し日が同じなら記録済みと返し、違えば断る
        val again = keeping.get(x.id) == Returned({ shelf: shelfOf(x.id), day: x.day })
        all {
          handover' = handover.set(clerk, if (accept or again) Recorded else Rejected),
          keeping' = if (accept) keeping.set(x.id, Returned({ shelf: shelfOf(x.id), day: x.day })) else keeping,
          firstDay' = if (accept and firstDay.get(x.id) == 0) firstDay.set(x.id, x.day) else firstDay,
          wrongReply' = (wrongReply or (accept or again) != returnReply(x.id, x.day)), off' = off,
        }
    | _ => all { false, stutter }
  }
  action stutter = all { off' = off, keeping' = keeping, handover' = handover, firstDay' = firstDay, wrongReply' = wrongReply }
  action step = {
    nondet id = ids.oneOf()
    nondet shelf = Set("棚A", "棚B").oneOf()
    nondet clerk = clerks.oneOf()
    nondet day = Set(3, 4).oneOf()
    any { look(id, shelf), keep(id), open(clerk, id, day), giveBack(clerk), stutter }
  }
  // 変異の step。keep の代わりに、二つに分けた遷移を使う。
  action stepSplit = {
    nondet id = ids.oneOf()
    nondet shelf = Set("棚A", "棚B").oneOf()
    nondet clerk = clerks.oneOf()
    nondet day = Set(3, 4).oneOf()
    any { look(id, shelf), recheck(id), keepAfterRecheck(id), open(clerk, id, day), giveBack(clerk), stutter }
  }

  // ---- 確かめる性質 ----
  // 荷物の預かりの業務知識「常に成り立つ条件」：一つの棚にある預かり中の荷物は、一つまでである。
  val oneOnShelf = tuples(ids, ids).forall(((a, b)) => a != b and isKept(a) and isKept(b) implies shelfOf(a) != shelfOf(b))
  // 荷物の預かりの永続化「保存の保証」：荷物一つの預かりを一件だけにする。
  val oneForRequest = ids.forall(id => shelfOf(id) != "" implies earlier(id) == Set())
  // 荷物の預かりの業務知識「荷物の引渡し」：断られたら、預かりは変わらない。
  val firstDayKept = ids.forall(id => firstDay.get(id) != 0 implies keeping.get(id) == Returned({ shelf: shelfOf(id), day: firstDay.get(id) }))
  // 荷物の預かりの業務知識「荷物の預け入れ」：条件を満たせば、預かり中の預かりが一件でき、記録した日が預けた日になる。
  // 荷物の預かりの永続化「操作の競合」：引渡し日が同じなら記録済みと返し、違えば断る
  val replyAsDecided = not(wrongReply)

  // 今の決まりと、決まりを一つ外したもの
  val asDecided = off == Set() implies (oneOnShelf and oneForRequest and firstDayKept and replyAsDecided)
  val offRecheckShelf = off == Set(RecheckShelf) implies oneOnShelf
  val offFreeOnReturn = off == Set(FreeOnReturn) implies replyAsDecided
  val offCheckRequest = off == Set(CheckRequest) implies oneForRequest
  val offRecheckKept = off == Set(RecheckKept) implies firstDayKept
  // 決まりは外さず、確かめ直すことと残すことを分けたもの。--step stepSplit で動かす。
  val splitKeep = off == Set() implies oneOnShelf

  // ---- 場面があることを確かめる。無ければ、上の「違反が無い」は何も調べていない ----
  // 引き渡して空いた棚に、別の荷物を預かる。
  run shelfReusedTest = start(Set()).then(look(1, "棚A")).then(keep(1)).then(open(1, 1, 3)).then(giveBack(1))
    .then(look(2, "棚A")).then(keep(2)).expect(keeping.get(1) == Returned({ shelf: "棚A", day: 3 }) and keeping.get(2) == Kept("棚A"))
  // 二人の係が、同じ棚を空いていると見てから、順に確定する。
  run bothSawFreeTest = start(Set()).then(look(1, "棚A")).then(look(2, "棚A"))
    .expect(Set(1, 2).forall(id => keeping.get(id) == Looked({ shelf: "棚A", sawFree: true })))
    .then(keep(1)).then(keep(2)).expect(keeping.get(1) == Kept("棚A") and keeping.get(2) == Refused)
  // 引渡しの後に、同じ預け入れと、同じ引渡しの記録が、もう一度届く。
  run resentAfterReturnTest = start(Set()).then(look(1, "棚A")).then(keep(1)).then(open(1, 1, 3)).then(giveBack(1))
    .then(look(3, "棚A")).then(keep(3)).then(open(2, 1, 3)).then(giveBack(2))
    .expect(keeping.get(3) == Earlier and handover.get(2) == Recorded and keeping.get(1) == Returned({ shelf: "棚A", day: 3 }))
  // 二人の係が、同じ荷物を預かり中と見てから、違う引渡し日を順に記録する。
  run bothSawKeptTest = start(Set()).then(look(1, "棚A")).then(keep(1)).then(open(1, 1, 3)).then(open(2, 1, 4))
    .then(giveBack(1)).then(giveBack(2)).expect(handover.get(2) == Rejected and keeping.get(1) == Returned({ shelf: "棚A", day: 3 }))
}
