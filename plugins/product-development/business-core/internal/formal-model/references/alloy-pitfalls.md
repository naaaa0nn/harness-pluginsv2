# Alloy のモデルの落とし穴

探索範囲が想定より狭い、式の意味が決まりと違う、決まりが効いていない、という、検査が合格したままでは気づけない誤りと、それを見つける command を示す。

## 順序はスロットの sig につける

`util/ordering[X]` は X の原子に一列の順序（`first`、`next`、`prev`）を与えるが、X の範囲を「ちょうど n」にする。`open util/ordering[Task]` として `for 4` で回すと、仕事がちょうど 4 つの例だけを調べ、3 つ以下の例を一つも調べない。範囲の上限より少ない個数で起きる反例を取りこぼす。

数える sig に順序が要るときは、順序をつけたスロットの sig を置き、数える sig をその部分集合にして、最初のスロットから詰めて置く。

```alloy
open util/ordering[Slot]
sig Slot {}
// 仕事はスロットの一部。順序はスロットにつける。
sig Task in Slot {}
// 仕事は最初のスロットから詰めて置く。
fact slotPrefix { all t: Task - first | t.prev in Task }
```

スロットはちょうど n 個、仕事は 0 個から n 個までである。仕事が一つ以上ある場合は、前のスロットをたどると先頭に届く。使っていないスロットが業務の式に影響しない場合に使う。

## 扱う個数の下限と上限を書き、境界の例を置く

形式モデルの冒頭に、扱う個数の下限と上限を書く。そのうえで、範囲より少ない個数の例と、下限の個数の例を `run ... expect 1` で置き、範囲が「n 以下」で保たれていることを毎回確かめる。

```alloy
run emptyTasks { no Task } for 5 expect 1
run fewerTasksThanScope { #Task = 3 } for 5 expect 1
```

`exactly` を付けた範囲や、`fact` に `#X = n` を書いた場合も同じ落とし穴が起きるので、順序の有無にかかわらず境界の run を置く。`#X` は `Int` のビット幅の中でしか数えられない。`4 Int` の上限は 7 なので、`#Task = 8` は意図した個数を表さない。

## 決まりが単独で拒むかを確かめる

成立例を探す `run` だけでは、各決まりを表す `pred` がそれぞれ機能するかは分からない。単独で結果を拒否するはずの決まりには、ほかの決まりをすべて満たし、その決まりだけに違反する例を探す `run` を置く。

次の例は、機材キットの親子に三つの決まりを置く。親をたどって自分に戻らない（1）、親と子は同じ拠点にある（2）、祖先はすべて同じ拠点にある（3）。

```alloy
sig Center {}
sig Kit { center: one Center, parent: lone Kit }
pred noCycleOk { no k: Kit | k in k.^parent }
pred sameCenterOk { all k: Kit | some k.parent implies k.parent.center = k.center }
pred ancestorsSameCenterOk { all k: Kit | k.^parent.center in k.center }
// allExcept は、番号の決まりを課さない。allBut は、その決まりだけを破る。
pred allExcept[k: Int] {
  k != 1 implies noCycleOk
  k != 2 implies sameCenterOk
  k != 3 implies ancestorsSameCenterOk
}
pred allBut[k: Int] {
  allExcept[k]
  k = 1 implies not noCycleOk
  k = 2 implies not sameCenterOk
  k = 3 implies not ancestorsSameCenterOk
}
// 循環は、ほかの決まりが通す形を、循環を禁じる決まりだけが拒む。
run onlyNoCycleRejects { allBut[1] } for 4 expect 1
```

この `run` が UNSAT なら、探索範囲の不足、残りの決まりの矛盾、共通の `fact` による成立例の除外、ほかの決まりからの導出、モデルが決まりを誤って表していることのいずれかが原因である。他から導かれる決まりには、単独で拒む run ではなく含意の check を置き、どの決まりから導かれるかを注記する。上の例では、3 は 2 から導かれる（親子が同じ拠点なら、何段たどっても同じ拠点である）。

```alloy
// 祖先の拠点の決まりは、親子の拠点の決まりから導かれる（範囲 4 で確かめた）。
check ancestorsFollow { allExcept[3] implies ancestorsSameCenterOk } for 4 expect 0
run ancestorsFollowPremise { allExcept[3] and some Kit.parent.parent } for 4 expect 1
```

有限の範囲での UNSAT からは、どの大きさでも導かれるとは言えない。含意や冗長と書くときは、確かめた範囲を添える。

## 変わる事実ごとに、変更を許す操作を確かめる

状態遷移のモデルでは、変わる関係ごとに、それが変わったなら変更を許す操作のどれかが同じ遷移で起きた、という check を置く。量化は、変わったもの一つずつに対して書く。関係全体で「何かの操作が起きた」と書くと、ある予約の確定と同時に別の予約の状態が変わる書き忘れを見逃す。

```alloy
// どの予約の状態も、その予約への確定か取消でしか変わらない。
check statusChangesOnlyByActions {
  always all r: Reservation | r.status' != r.status implies (confirm[r] or cancel[r])
} for 3 but 1..6 steps expect 0
```

確定の効果を `r.status' = Confirmed` とだけ書いたモデルでは、この check が反例（ほかの予約の状態も同じ遷移で変わる列）を出す。
