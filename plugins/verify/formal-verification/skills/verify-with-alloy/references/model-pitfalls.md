# Alloy のモデルの落とし穴

ここに置くのは、範囲が思ったより狭い、式が決まりと違うことを言っている、決まりが働いていない、という緑のまま気付かれない誤りと、それを見つける command である。

## 順序は数える sig ではなく、枠につける

`util/ordering[X]` は X の原子に一列の順序（`first`、`next`、`prev`）を与えるが、X の範囲を「ちょうど n」にする。`open util/ordering[Task]` として `for 4` で回すと、仕事がちょうど 4 つの例だけを調べ、3 つ以下の例を一つも調べない。最小の反例が置かれやすい小さな形を全部取りこぼすので、小スコープ仮説の前提が崩れる。

数える sig に順序が要るときは、順序をつけた枠の sig を置き、数える sig をその部分集合にして、最初の枠から詰めて置く。

```alloy
open util/ordering[Slot]
sig Slot {}
// 仕事は枠の一部。順序は枠につける。
sig Task in Slot {}
// 仕事は最初の枠から詰めて置く。
fact slotPrefix { first in Task and all t: Task - first | t.prev in Task }
```

枠はちょうど n だが、仕事は 1 以上 n 以下になる。この形は、仕事が 0 個の形を調べなくてよく、使っていない枠を式が読まないときだけ使える。

## 扱う個数の下限と上限を書き、境界の例を置く

モデルの冒頭に、扱う個数の下限と上限を書く。そのうえで、範囲より少ない個数の例と、下限の個数の例を `run ... expect 1` で置き、範囲が「n 以下」で保たれていることを毎回確かめる。

```alloy
run fewerTasksThanScope { #Task = 3 } for 5 expect 1
```

`exactly` を付けた範囲や、`fact` に `#X = n` を書いた場合も同じ落とし穴が起きるので、順序の有無にかかわらず境界の run を置く。`#X` は `Int` のビット幅の中でしか数えられない。`4 Int` の上限は 7 なので、`#Task = 8` は意図した個数を表さない。

## 決まりが単独で拒むかを確かめる

決まりを写した pred がそれぞれ働くことは、通る形を探す run だけでは分からない。単独で拒むと期待する決まりには、その決まりだけを外すと通り、その決まりだけが拒む例を探す run を置く。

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

この run が UNSAT なら、範囲の不足、残りの決まりどうしの矛盾、共通の `fact` が例を消している、その決まりが他の決まりから導かれる、決まりの写し違い、のどれかである。他から導かれる決まりには、単独で拒む run ではなく含意の check を置き、どの決まりから導かれるかを注記する。上の例では、3 は 2 から導かれる（親子が同じ拠点なら、何段たどっても同じ拠点である）。

```alloy
// 祖先の拠点の決まりは、親子の拠点の決まりから導かれる（範囲 4 で確かめた）。
check ancestorsFollow { allExcept[3] implies ancestorsSameCenterOk } for 4 expect 0
run ancestorsFollowPremise { allExcept[3] and some Kit.parent.parent } for 4 expect 1
```

有限の範囲での UNSAT からは、どの大きさでも導かれるとは言えない。含意や冗長と書くときは、確かめた範囲を添える。

## 変わる事実ごとに、変えてよい行いを確かめる

列のモデルでは、変わる関係ごとに、それが変わったなら変えてよい行いのどれかが同じ一歩で起きた、という check を置く。量化は、変わったもの一つずつに対して書く。関係全体で「何かの行いが起きた」と書くと、ある予約の確定と同時に別の予約の状態が変わる書き忘れを見逃す。

```alloy
// どの予約の状態も、その予約への確定か取消でしか変わらない。
check statusChangesOnlyByActions {
  always all r: Reservation | r.status' != r.status implies (confirm[r] or cancel[r])
} for 3 but 1..6 steps expect 0
```

確定の効果を `r.status' = Confirmed` とだけ書いた版では、この check が反例（ほかの予約の状態も同じ一歩で変わる列）を出す。

## CLI で対象の検査を走らせる

Alloy 6 は JDK 17 以上で動く一つの jar である。CLI は 6.2 から使え、`java -jar org.alloytools.alloy.dist.jar exec -f -t none <model.als>` で全 command を走らせ、各 command の SAT と UNSAT を一行ずつ出す。6.2.0 では、結果が `expect` と違うと 0 以外で終わる。使える引数は版で変わるので、`java -jar org.alloytools.alloy.dist.jar help` で確かめる。jar を直接走らせるときは、`-o <作業場所のディレクトリ>` で出力先を作業場所に指定する。省くと、実行したディレクトリにモデル名のディレクトリと `receipt.json` ができ、対象の repository に検証の出力が混ざるからである。反例を業務の担当者と図で見ながら話すときは、`gui` で開いて可視化する。
