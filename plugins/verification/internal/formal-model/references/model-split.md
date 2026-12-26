# 形式モデルをファイルに分ける

検査のファイルが増えたときに、一つのモデルを構造、行い、検査の層に分ける形と、分けて生まれる空振りを書く。ここで扱う実行条件は Alloy 6.2.0 の CLI（`exec`）である。

## 層の置き方

```text
<対象>/core.als     sig と、どの検査にも課す fact（業務の決まり）
<対象>/events.als   初期状態、行いの pred、stutter、traces の fact。core を open する
check_<問い>.als     assert、前提の pred、command。core と events を open する
```

- 検査のファイルは問いごとに一つにする。どの検査のファイルも同じ core と events を open していれば、同じ列を調べる。core が二つの経路で open されても、`sig` は一つとして扱われる。
- 行いを条件に含めず変わらない関係だけを問う検査は、core だけを open する。traces の `fact` を読み込まないので、どの形がありうるかを行いと切り離して調べられる。`var` の関係を問う検査は、core だけを open しない。時相の演算子の無い `fact` と式は最初の時点しか縛らず、後の時点の違反を一つも調べないまま緑になる。
- 別の対象にまたがる問いは、すでにある core を open して `sig` を足す。同じ `sig` を別の core に書き直さない。
- `var` の無い検査のファイルには、手数の範囲（`steps`）を書けない（`You cannot set a scope on "steps" in static models` で止まる）。

## open のパスの解決

- open のパスは、メインのファイルの `module` 宣言が決める根から解決する。宣言の無いメインは、自分のディレクトリを根にする。検査のファイルを根以外のディレクトリに置くなら、そのファイルに根からのパスを `module` で名乗らせる。名乗らないと `File cannot be found` で止まる。
- 開かれる側の `module` の名前は、パスと違っても誤りにならない。名前とパスをそろえるのは書き手の規律で、道具は照合しない。
- 日本語のファイル名とディレクトリ名は open できる。ただし言語仕様の字句規則は ASCII を記すので、Alloy のほかの version や、ほかのツールでの保証には使わない。

## 前提を pred にして付ける

open した `fact` は外せないので、検査ごとに付け外す前提は `pred` にする。

```alloy
// 同じ通知が二度届かないなら、取消は戻らない。
check staysUnderPremise { noDuplicate implies cancelledStays } for 3 but 1..8 steps expect 0
// 前提を外すと、再配送で取消が戻る反例が出る。前提は実装か基盤が保証する。
check staysWithoutPremise { cancelledStays } for 3 but 1..8 steps expect 1
// 前提の下で、確定のあと取消の場面に届く。
run staysUnderPremisePremise { noDuplicate and reachesCancelAfterConfirm } for 3 but 1..8 steps expect 1
```

- 初期状態に課す前提は初期条件に、すべての時点で成り立つ前提は `always` で書く。初期条件は実行の出発点を限定する。
- 全期間の環境の保証を仮定するなら `(always A) implies (always P)`、各時点で条件が成り立ったときの義務なら `always (A implies P)` と書く。二つは除く反例が違う。
- この例では `staysUnderPremisePremise` の一つの run で、配送の前提と、確定後に取消へ届く場面を同時に満たす。

## 分割で生まれる空振り

- **検査のファイルを走らせ忘れる。** 共有の層を読み込めても、別のファイルの検査を走らせた証拠にはならない。検査のファイルをすべて実行の対象に入れ、走らせた command の名前の集合を前後で比べる。
- **共有の層に `fact` を足して、別の検査を空振りにする。** ある検査の反例を消すために足した `fact` は、ほかの検査のファイルの例も黙って消す。共有の層を変えたら、すべての検査のファイルを走らせ直す。
- **前提を増やして緑にする。** 前提つきの緑は「その前提を誰かが守るなら」という条件つきの結論である。前提を誰が守るかが資料から決まらないなら、緑ではなく未決として返す。
