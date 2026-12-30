# security-convention の試験

リポジトリ共通の [検証入口](../../../../../scripts/validate.sh) は、PostgreSQL の設定・判定・終了コードを接続なしで確かめる [試験](test-postgresql.py) を実行する。[Semgrep の試験](test-semgrep.sh) は Go、TypeScript、PL/pgSQL の合成コードをローカル規則で走査する。Semgrep が無い場合は未実行と表示する。`SEMGREP_BIN` で実行ファイルを指定できる。

## PostgreSQL の実 DB 試験

[Docker 用の試験](run-postgresql.py) の絶対パスを `runner` に設定し、Python 3.10 以降で実行する。ローカルの Docker Unix ソケットと、指定版の公式 `postgres` イメージが Docker に必要。DB と `psql` は使い捨てコンテナ内で起動する。

```sh
python3 -B "$runner" 15 --tls
python3 -B "$runner" 18 --tls
python3 -B "$runner" 19 --tls
```

引数には15〜19のメジャー版を一つ渡す。`--tls` は HBA の変異と TLS 接続試験を加える。コンテナは `--pull=never --network none` で起動する。イメージの取得、ホストへのポート公開、ホストマウントは行わない。

正常構成のカタログは最小権限のログインで読む。各 SQL 変異は個別のトランザクションで戻し、意図した項目の違反や、対象・宣言の不足による未確認を照合する。実ログインで本人・他者・主体なしの RLS とセッション再利用を確かめる。TLS 試験では HBA を元に戻してから、正しい接続と平文・不一致のホスト名・別 CA の拒否を確認する。試験の終了時には、その実行で作ったコンテナと無名ボリュームを削除する。
