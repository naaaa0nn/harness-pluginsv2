# ツール

機械で言えることは機械に言わせ、人は機械で言えないことだけを読む。この資料は、新しい module でツールを整えるときと、設定を直すときに読む。例の module path は `example.com/library` である。

## `go.mod`

`go 1.27` を明示し、`toolchain` の行は書かない。開発ツールは `tool` directive で固定し、`go tool <名前>` で呼ぶ。`go install ...@latest` を手順に書かない。本番の module に `replace` を残さない。

```
module example.com/library

go 1.27

tool (
	example.com/library/tools/closedtypes
	github.com/go-gremlins/gremlins/cmd/gremlins
	github.com/golangci/golangci-lint/v2/cmd/golangci-lint
	github.com/sqlc-dev/sqlc/cmd/sqlc
	go.uber.org/mock/mockgen
	golang.org/x/tools/cmd/goimports
	golang.org/x/vuln/cmd/govulncheck
)
```

## `.golangci.yml`

リポジトリの直下に一つ置く。`depguard` は依存の向きをコンパイルの次に早く守る。標準の `errors` を import してよいのはエラーの分類を持つ package だけで、ドメインは記録、JSON、永続化、入口のプロトコルを知らない。`gochecksumtype` の既定は、`default` がある型 switch の漏れを見逃すので、`default-signifies-exhaustive: false` を必ず書く。`//nolint` を付けるなら、linter の名前と理由を書く。`enable-all` から場当たりで外すことはしない。

```yaml
version: "2"
linters:
  default: none
  enable: [govet, staticcheck, errcheck, unused, exhaustive, gochecksumtype, nilnil, nilnesserr, forbidigo, depguard, nakedret, noctx, errorlint]
  settings:
    govet:
      enable: [copylocks, nilness]
    gochecksumtype:
      default-signifies-exhaustive: false
    exhaustive:
      check: [switch, mapliteral]
      default-signifies-exhaustive: false
    errcheck:
      check-type-assertions: true
      check-blank: true
    nakedret:
      max-func-lines: 0
    forbidigo:
      analyze-types: true
      forbid:
        - pattern: ^fmt\.Print.*$
          msg: 記録は注入された logger で行う
        - pattern: ^log\.(Print|Fatal|Panic).*$
          msg: 記録は注入された logger で行う
        - pattern: ^slog\.(Default|SetDefault)$
          msg: logger は組み立てで作って注入する
        - pattern: ^panic$
          msg: panic を書かない。error を返す
    depguard:
      rules:
        all:
          files: ["$all", "!**/internal/crosscutting/errors/**"]
          deny:
            - {pkg: math/rand$, desc: math/rand/v2 を使う}
            - {pkg: io/ioutil, desc: os と io を使う}
            - {pkg: errors$, desc: エラーの分類を持つ package を使う}
        domain:
          files: ["**/domain/**"]
          deny:
            - {pkg: log/slog, desc: ドメインは記録しない}
            - {pkg: encoding/json, desc: ドメインの型に JSON を持ち込まない}
            - {pkg: github.com/jackc/pgx, desc: ドメインは永続化を知らない}
            - {pkg: connectrpc.com/connect, desc: ドメインは入口のプロトコルを知らない}
  exclusions:
    paths: [sqlcgen, gen]
    rules:
      - {path: _test\.go$, linters: [forbidigo]}
formatters:
  enable: [gofmt, goimports]
  settings:
    goimports:
      local-prefixes: [example.com/library]
```

## 型の漏れと、検証していない値を止める

Go のコンパイラは、分岐の漏れ、書き忘れた項目、検証を通っていない空の値を止めない。次の順で、手前で止まる形を選ぶ。

1. **interface のメソッドにする。** 形ごとに違う振る舞いは、和型のメソッドに置く。形かメソッドを足すと、全部の形で決めるまでコンパイルが通らない。
2. **型 switch にする。** 和型の外で形ごとに変換するとき（応答や行への変換など）に使う。漏れは `gochecksumtype` が止める。
3. **封じた値の `switch` か、package 変数の対応表にする。** 形ごとに持つ値が違わないときに使う。漏れは `closedtypes` が止める。

`default` は書いて error を返す。動いている間に来た知らない値を受けるためであり、漏れの代わりにはしない。

`closedtypes` は、既存の lint が見ない所を見る検査である。[ソース](../assets/closedtypes/main.go)を対象の module の `tools/closedtypes/` に写し、`go get golang.org/x/tools` で依存を足して、`go tool closedtypes ./...` で走らせる。

| 止めるもの | 例 |
|---|---|
| 封じた値の漏れ | `Status` の `switch` か対応表に、`StatusLost` が無い |
| 検証を通っていない値 | `var id loan.BorrowerID`、`loan.Status{}`、対応表に無いキーの一つの値での読み取り |
| 書き忘れた項目 | `Receipt{Status: s}` に `Borrower` が無い |
| 和型の `nil`、型アサーションでの分岐、ポインタ、外での埋め込み | `return nil`、`l.(OnLoan)`、`&Lost{}` |
| 封じ損ね | `//sumtype:decl` の無い和型、`const` で作った列挙、封じた値への代入 |

失敗（`nil` でない error か `false`）と一緒に返す空の値、`_test.go` の空の値、生成したコードは指摘しない。`if s == StatusLost` での分岐と、`make([]T, n)` の空の要素は見つけられない。全部の値で分けるなら `switch` を使い、slice は `append` で作る。

## 生成コードと CI

sqlc の生成先は `sqlcgen`、mock の生成先は所有する package の直下の `mock` である。生成は `go:generate` で行ってコミットし、CI で生成し直して差分が無いことを確かめる。生成コードを手で直さない。CI では、コミットの前の六つの検査に加えて `go tool govulncheck ./...` を走らせる。テストを build tag で分けず、`go test ./...` で全部が走るようにする。Pull Request では、変えた行だけを `gremlins` で壊し、テストが気づかない所を挙げる。比べる branch との差分が要るので、履歴を全部取得する。
