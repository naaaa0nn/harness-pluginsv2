# 同じ状態と操作を複数の検査で共有する

同じ状態と操作を扱う問いは、初期条件、前提、遷移の単位が共通なら同じモデルで調べる。前提や遷移の単位が異なり、検査ごとの条件で区別できない問いはモデルを分ける。Alloy の実行条件は 6.2.0 の CLI（`exec`）である。

## 層の置き方

```text
<対象>/core.als     sig と、どの検査にも課す fact（業務の決まり）
<対象>/events.als   初期状態、操作の pred、stutter、traces の fact。core を open する
check_<問い>.als     assert、前提の pred、command。core と events を open する
```

- 検査のファイルは問いごとに一つにする。どの検査のファイルも同じ core と events を open していれば、同じ実行列を調べる。core が二つの経路で open されても、`sig` は一つとして扱われる。
- 操作を条件に含めず変わらない関係だけを問う検査は、core だけを open する。traces の `fact` を読み込まないので、どの形がありうるかを操作と切り離して調べられる。`var` の関係を問う検査は、events も open して遷移を含める。全時点で成り立つべき条件には `always` を使う。時相演算子を使わない `fact` と式は初期状態だけで評価されるため、遷移後の違反を見逃しうる。
- 別の対象にまたがる問いは、すでにある core を open して `sig` を足す。同じ `sig` を別の core に書き直さない。
- `var` の無い検査のファイルには、ステップ数の範囲（`steps`）を書けない（`You cannot set a scope on "steps" in static models` で止まる）。
- 検査のファイルをすべて実行の対象に入れ、走らせた command の名前の集合を前後で比べる。共有の層に足した `fact` は、ほかの検査の例も黙って消すので、共有の層を変えたら、すべての検査を走らせ直す。

## open のパスの解決

- open のパスは、メインのファイルの `module` 宣言が決めるルートから解決する。宣言の無いメインは、自分のディレクトリをルートにする。検査のファイルをルート以外のディレクトリに置くなら、そのファイルにルートからのパスを `module` で宣言する。宣言しないと `File cannot be found` で止まる。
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

## Quint の状態機械と検査を分ける

invariant、テストの `run`、ガードを外した `step` が増え、一つのファイルで定義と検査の対応を追いにくくなったら、状態機械（型、変数、`init`、操作、`step`）の module と、検査（invariant の `val`、`run`、ガードを外した変異体の step）の module を別のファイルに分け、検査の module から `import <状態機械の module 名>.* from "./<ファイル名>"` で読み込む。import したモジュール間では状態変数を共有するので、検査の側を `--main` に指定した `run`、`test`、`verify` は、同じ状態機械を調べる。

import に書くのは module の名前で、ファイルの名前ではない。二つは別々に決められる。module の名前に使えるのは ASCII の識別子だけで、ファイルの名前には日本語も使える。分けた形式モデルでは、どの module を検査するかを `--main` で必ず指定し、期待した検査が走ったか（`test` のテスト名と件数、`run` が検査した invariant の名前）を出力で確かめる。終了コードだけでは、実行されなかった検査に気づけない。

Quint には、すべての検査に課す前提を別に書く場所（Alloy の `fact`）が無い。環境の前提は、step にどの操作を入れるかで表す。
