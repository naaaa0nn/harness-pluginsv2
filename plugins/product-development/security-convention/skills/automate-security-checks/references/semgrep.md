# 同種の弱点を構造で止める

**横断検索で特定した禁止事項のうち、コード構造で判定できるものを自作ルールで止める。** 例えば認可を通す API があるコードベースで、保護対象への直接アクセスを許すと別の経路で利用者の情報が漏れる。Semgrep で禁止する API 呼び出しを検出する。業務条件や実行時に通る処理によって許可・拒否が決まるなら、Semgrep の用途は検査対象の候補を挙げることにとどめ、実際の許可・拒否の検査を採る。

ルールごとに、推奨 API の利用、安全な書き方の変形、禁止呼び出し、import の別名、ラッパーの定義を含むテストを用意する。許可されたコードを通し、禁止呼び出しに対象のルール ID が付くことを確かめる。人が判断するのは、禁止する構造が全経路に当てはまるか、例外を許すか。修正は呼び出し側と、必要に応じて安全な API へ置く。

Semgrep CE 1.190.0 で、合成ルールと対象ファイルに対して実行した形。ca_bundle は実行環境で信頼する CA ファイルを、settings、log、rule、source は再現用の入出力を指す。

```sh
SSL_CERT_FILE="$ca_bundle" SEMGREP_SETTINGS_FILE="$settings" SEMGREP_LOG_FILE="$log" \
semgrep scan --oss-only --metrics=off --disable-version-check --strict --error \
  --json --no-git-ignore --disable-nosem --config "$rule" "$source"
```

信頼済みルールと予定した対象に対し、実際に走査したパス、ルール、エラー、検出を照合する。`--error` が無いと検出があっても `0`。`--strict` でも対象ゼロは `0` になり、構文エラーが報告されない入力もあるため、構文を保証する既存検査を併用する。コメントで検出を抑制できないよう、`--disable-nosem` を指定する。ラッパーの呼び出しだけでは検出できない規則なら、定義の側も対象にする。

## SQL 本文の組み立て

上のコマンドの `rule` に [SQL 組み立ての規則](../assets/sql-construction.yaml) を指定する。Go の `database/sql`・`pgx` と TypeScript の `pg` で、同じ関数内で SQL 本文に届く文字列の連結、整形、テンプレート補間を検出する。PL/pgSQL では SQL ファイルの行頭に始まる `EXECUTE` の同一行で、連結と `format` の `%s` を調べる。

Go の `strings.Join`、TypeScript の配列の `.join()`、未知の型や独自ラッパー、関数をまたぐ組み立て、SQL ビルダーは別にレビューする。PL/pgSQL では事前に組み立てた変数、複数行の連結、複雑な書式も確認する。検出時は構造に入る値の出所をたどり、値はバインド引数に分け、識別子と並び順は許可済みのキーから選ぶ。
