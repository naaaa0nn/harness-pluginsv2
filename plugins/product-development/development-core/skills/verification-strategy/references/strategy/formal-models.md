# 操作順が入り組むときは設計をモデルで検証する

関係が二つ以上重なるか、関係の両側に操作があり、人が組み合わせを追い切れないときは Alloy で反例を探す。一意制約とテストで違反を直接確かめられるなら、モデルを作る必要はない。

## 同じ命題を集合と関係で表す

業務の命題を「すべての本について、返却されていない貸出は高々一件」とする。Alloy では、本の集合と貸出の集合を定義し、各貸出がどの本に対応するかを関係で表す。本ごとに未返却の貸出を選び、その件数について同じ命題を書く。検査では、未返却の貸出が二件以上ある本を反例として探す。

DB では未返却の貸出の本 ID に一意性を課す。テストでは同じ本への二件の貸出を試し、未返却の貸出が一件だけ残ることを確かめる。

このモデルの `check` では、本と貸出をそれぞれ三つまで、実行を八ステップまで調べて反例が出なかった。貸出前に未返却の貸出を調べる条件を外すと、二重貸出の反例が出た。

```alloy
// すべての本について、返していない貸出は多くても一件
sig Book {}
sig Loan { book: one Book }
var sig Lent in Loan {}          // 貸した貸出
var sig Returned in Lent {}      // 返した貸出
fun unreturned: set Loan { Lent - Returned }

pred lend[l: Loan] {
  l not in Lent
  no unreturned & book.(l.book)        // RULE 貸出の前の条件
  Lent' = Lent + l and Returned' = Returned
}
pred giveBack[l: Loan] { l in unreturned and Lent' = Lent and Returned' = Returned + l }
pred stay { Lent' = Lent and Returned' = Returned }
fact { no Lent and always (stay or some l: Loan | lend[l] or giveBack[l]) }

AtMostOne: check { always all b: Book | lone unreturned & book.b } for 3 but 1..8 steps
```

## 読み取りと書き込みを別の操作に分ける

貸出の読み取りと書き込みを一つの操作にすると、別々の窓口が利用者の貸出を四冊と読み、両方が書き込んで六冊になる順序は表せない。初期状態、読み取りと判定、書き込みを分け、途中に別の操作や停止が入ることをモデルに含める。二重貸出を検査した上のモデルでは、読み取りと書き込みを一つの操作にまとめた。検査範囲では二重貸出の反例は出なかった。二つの窓口の読み取りと書き込みを分けたモデルでは、両方が空きを読んでから書く反例が出た。上限を扱うモデルでは、上限に達していない場合に一件の貸出が成立しうることも確かめる。

検査は指定した大きさの範囲で行う。上限を小さくして試すと競合を探しやすいが、元の上限での成立は確かめられない。反例が見つからなくても、検査した範囲と前提に限って結果を記録する。

モデルからは、実際の DB の分離レベル、時刻、ロック待ちやリトライの費用は分からない。見つけた反例の初期状態と操作順は、[実物で再現するテスト設計](../tests/design-test-cases.md)に渡す。
