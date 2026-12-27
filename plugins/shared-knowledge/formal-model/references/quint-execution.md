# Quint の実行と分割

## 状態機械を読み込む

invariant、テストの `run`、ガードを外した step が増えて一つのファイルで追えなくなったら、状態機械（型、変数、`init`、操作、`step`）の module と、検査（invariant の `val`、`run`、ガードを外した変異体の step）の module を別のファイルに分け、検査の側から `import <状態機械の module 名>.* from "./<ファイル名>"` で読み込む。import は状態変数を写さずに共有するので、検査の側を `--main` に指定した `run` と `test` は、同じ状態機械を調べる（0.35.0 の `run` と `test`）。`quint verify` を使う形式モデルは、状態機械と検査を単一ファイルに置く。

import に書くのは module の名前で、ファイルの名前ではない。二つは別々に決められる。module の名前に使えるのは ASCII の識別子だけで、ファイルの名前には日本語も使える。分けた形式モデルでは、どの module を検査するかを `--main` で必ず指定し、期待した検査が走ったか（`test` のテスト名と件数、`run` が検査した invariant の名前）を出力で確かめる。終了値だけでは、走らなかった検査に気づけない。

Quint には、すべての検査に課す前提を別に書く場所（Alloy の `fact`）が無い。環境の前提は、step にどの操作を入れるかで表す。

## 検査を実行する

Quint は npm の `@informalsystems/quint` で入れる。対象の Quint の version は 0.35.0 である。`typecheck`、`test`、`run`（既定は Rust の評価器）、`verify`（Apalache または TLC）を使う。`verify` は JDK を要し、`JAVA_HOME` の JDK を使う。Apalache は初回に自動で取得される。引数と既定値は Quint の version で変わるので、`quint <command> --help` で確かめる。`quint run` と `quint verify` は、違反を見つけると 0 以外で終わる。

`--temporal` は、扱う時相式に対応する検査器で実行する。Apalache が扱える時相式には制限がある。有限の状態を扱う時相検査は TLC を使い、指定した性質が実際に検査されたことを出力で確認する。

0.35.0 の `typecheck` は、`any` の枝で代入先の変数の集合が違うと失敗する。どの枝にも代入が無い変数は、単独の検査では見逃し、シミュレーションの状態から落ちる。全変数を代入する `stutter` を枝に入れて、操作で書き忘れた代入を検出する。

トレースを実装のテストへ渡すときは、[モデルの操作の列を、実装で動かして比べる](replay-on-implementation.md)に従う。
