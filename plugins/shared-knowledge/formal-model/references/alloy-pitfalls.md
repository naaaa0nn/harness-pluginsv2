# Alloy のモデルの落とし穴

検査が合格したままでは気づけない誤りと、それを見つける command を示す。

## 決まりが単独で拒むかを確かめる

単独で結果を拒否するはずの決まりには、ほかの決まりをすべて満たし、その決まりだけに違反する例を探す `run` を置く。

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

含意や冗長と書くときは、確かめた範囲を添える。

## 変わる事実ごとに、変更を許す操作を確かめる

状態遷移のモデルでは、変わる関係ごとに、それが変わったなら変更を許す操作のどれかが同じ遷移で起きた、という check を置く。量化は、変わったもの一つずつに対して書く。関係全体で「何かの操作が起きた」と書くと、ある予約の確定と同時に別の予約の状態が変わる書き忘れを見逃す。

```alloy
// どの予約の状態も、その予約への確定か取消でしか変わらない。
check statusChangesOnlyByActions {
  always all r: Reservation | r.status' != r.status implies (confirm[r] or cancel[r])
} for 3 but 1..6 steps expect 0
```

確定の効果を `r.status' = Confirmed` とだけ書いたモデルでは、この check が反例（ほかの予約の状態も同じ遷移で変わる列）を出す。
