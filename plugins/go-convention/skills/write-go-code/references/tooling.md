# ツール

機械で言えることは機械に言わせ、人は機械で言えないことだけを読む。この資料は、導入を勧めるツールと設定の例である。新しい module で整えるときと、いまの設定を見直すときに読み、各 repository の事情に合わせて育てる。例の module path は `example.com/library` である。

勧めるのは、同じコードなら同じ答えになり、コードだけで違反と言い切れる検査に限る。足すときも同じ条件で選び、違反で止まることと、よく似た正しいコードを止めないことを確かめてから入れる。

## `go.mod`

対象が使う Go の version を明示し（例は `go 1.27`）、`toolchain` の行は書かない。開発ツールは `tool` directive で固定し、`go tool <名前>` で呼ぶ。`go install ...@latest` を手順に書かない。本番の module に `replace` を残さない。

```
module example.com/library

go 1.27

tool (
	example.com/library/tools/closedtypes
	example.com/library/tools/layers
	github.com/go-gremlins/gremlins/cmd/gremlins
	github.com/golangci/golangci-lint/v2/cmd/golangci-lint
	github.com/sqlc-dev/sqlc/cmd/sqlc
	go.uber.org/mock/mockgen
	golang.org/x/tools/cmd/goimports
	golang.org/x/vuln/cmd/govulncheck
)
```

## `.golangci.yml`

リポジトリの直下に一つ置く。`enable-all` から場当たりで外すことはしない。

| 止めるもの | 検査 |
|---|---|
| 理由の無い `//nolint` | `nolintlint` |
| 握りつぶした失敗、`nil` と一緒に返す失敗 | `errcheck`、`nilerr`、`nilnil`、`nilnesserr`、`errorlint` |
| 途中で切れた DB の読み取りを、全件と扱う | `rowserrcheck` |
| 和型の漏れ。`default` があっても止める | `gochecksumtype` |
| 層が知ってはいけない外部の package | `depguard` |
| 時刻と ID の直接の取得、`panic`、飛ばしたテスト | `forbidigo` |
| 注入していない logger、値を埋め込んだメッセージ | `sloglint` |
| struct に持たせた `context.Context` | `containedctx` |
| 写しへの代入、時間どうしの掛け算 | `revive`、`durationcheck` |
| 必ず通るアサーション、別の goroutine の `require` | `testifylint` |
| `{pkg}_test` でないテストの package | `testpackage` |

`nilerr` を `repository`、`query`、`usecase` に限るのは、入口では「数として読めない」のように、失敗そのものが答えになるからである。生成したコードは、先頭の印を見て `golangci-lint` が外すので、path では外さない。

```yaml
version: "2"
linters:
  default: none
  enable: [govet, staticcheck, errcheck, unused, exhaustive, gochecksumtype, nilnil, nilnesserr, nilerr, forbidigo, depguard, nakedret, noctx, errorlint, nolintlint, rowserrcheck, sloglint, testifylint, testpackage, containedctx, durationcheck, revive]
  settings:
    govet:
      enable: [nilness]
    nolintlint:
      require-explanation: true
      require-specific: true
    gochecksumtype:
      default-signifies-exhaustive: false
    exhaustive:
      check: [switch]
      default-signifies-exhaustive: true
    errcheck:
      check-type-assertions: true
      check-blank: true
    rowserrcheck:
      packages: [github.com/jackc/pgx/v5]
    sloglint:
      no-global: all
      static-msg: true
      key-naming-case: snake
    testifylint:
      disable-all: true
      enable: [useless-assert, go-require]
    testpackage:
      skip-regexp: ^$
    revive:
      rules:
        - name: modifies-value-receiver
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
        - pattern: ^time\.(Now|Since|Until)$
          msg: 時刻は clock.Clock から得る
        - pattern: ^uuid\.New
          msg: ID は idgen.Generator から得る
        - pattern: ^testing\.(T|B|TB|F|common)\.Skip(f|Now)?$
          msg: テストを飛ばさない
    depguard:
      rules:
        all:
          deny:
            - {pkg: math/rand$, desc: math/rand/v2 を使う}
            - {pkg: encoding/json$, desc: encoding/json/v2 を使う}
        errors:
          files: ["$all", "!**/internal/crosscutting/errors/**"]
          deny:
            - {pkg: errors$, desc: エラーの分類を持つ package を使う}
        domain:
          files: ["**/domain/**", "**/internal/shared/vo/**"]
          deny:
            - {pkg: log, desc: ドメインは記録しない}
            - {pkg: math/rand, desc: ドメインは乱数を引かない。値で受け取る}
            - {pkg: crypto/rand, desc: ドメインは乱数を引かない。値で受け取る}
            - {pkg: encoding/json, desc: ドメインの型に JSON を持ち込まない}
            - {pkg: os, desc: ドメインは環境を読まない。値で受け取る}
            - {pkg: net/http, desc: ドメインは外部と通信しない}
            - {pkg: database/sql, desc: ドメインは永続化を知らない}
            - {pkg: github.com/jackc/pgx, desc: ドメインは永続化を知らない}
            - {pkg: connectrpc.com/connect, desc: ドメインは入口のプロトコルを知らない}
        usecase:
          files: ["**/usecase/**", "!$test"]
          deny:
            - {pkg: database/sql, desc: usecase は永続化をポート越しに使う}
            - {pkg: github.com/jackc/pgx, desc: usecase は永続化をポート越しに使う}
            - {pkg: connectrpc.com/connect, desc: usecase は入口のプロトコルを知らない}
            - {pkg: google.golang.org/protobuf, desc: usecase は入口のプロトコルを知らない}
        command:
          files: ["**/usecase/command/**", "!$test"]
          deny:
            - {pkg: log/slog, desc: command は記録せずに返す}
        entrance:
          files: ["**/handler/**", "!$test"]
          deny:
            - {pkg: database/sql, desc: 入口は usecase を呼ぶ}
            - {pkg: github.com/jackc/pgx, desc: 入口は usecase を呼ぶ}
        persistence:
          files: ["**/repository/**", "!$test"]
          deny:
            - {pkg: connectrpc.com/connect, desc: 永続化は入口のプロトコルを知らない}
  exclusions:
    rules:
      - {path: _test\.go$, linters: [forbidigo], text: '^use of `(fmt|log|slog|panic|time|uuid)'}
      - {path: internal/crosscutting/clock/, linters: [forbidigo], text: '^use of `time'}
      - {path: internal/crosscutting/idgen/, linters: [forbidigo], text: '^use of `uuid'}
      - {path-except: '/(repository|query|usecase)/', linters: [nilerr]}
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

`closedtypes` は、既存の lint が見ない所を見る、同梱の検査である。[ソース](../assets/closedtypes/main.go)を対象の module の `tools/closedtypes/` に写し、`go get golang.org/x/tools` で依存を足して、`go tool closedtypes ./...` で走らせる。

| 止めるもの | 例 |
|---|---|
| 封じた値の漏れ | `Status` の `switch` か対応表に、`StatusLost` が無い |
| 検証を通っていない値 | `var id loan.BorrowerID`、`loan.Status{}`、対応表に無いキーの一つの値での読み取り |
| 書き忘れた項目 | `Receipt{Status: s}` に `Borrower` が無い |
| 和型の `nil`、型アサーションでの分岐、ポインタ、外での埋め込み | `return nil`、`l.(OnLoan)`、`&Lost{}` |
| 封じ損ね | `//sumtype:decl` の無い和型、`const` で作った列挙、封じた値への代入 |

失敗（`nil` でない error か `false`）と一緒に返す空の値、`_test.go` の空の値、生成したコードは指摘しない。`if s == StatusLost` での分岐と、`make([]T, n)` の空の要素は見つけられない。全部の値で分けるなら `switch` を使い、slice は `append` で作る。

## 構成に合わせた検査

`layers` は、置き場から import してよい相手を確かめる、同梱の検査である。[勧める構成](package-layout.md)の表を、そのまま `allowed` に持つ。集約や文脈を足しても直さずに済み、置き場を変えたら `allowed` と `locate` を直す。[ソース](../assets/layers/main.go)を `tools/layers/` に写し、`go tool layers ./...` で走らせる。

| 止めるもの | 例 |
|---|---|
| 読む側と入口が、集約に触れる | `query` が `domain` を import する |
| 書く側が、読む側を使う | `usecase/command` が `usecase/query` を import する |
| 組み立ての外が、実装を知る | `handler` が `repository` を import する |
| 別の集約の内側を使う | `loan/domain` が `book/domain` を import する |
| 木に無い置き場 | `loan/model`、`internal/common` |

外部の package への依存は `depguard` が見る。間接の import と、`_test.go` は見ない。

## 生成コードと CI

sqlc の生成先は `sqlcgen`、mock の生成先は所有する package の直下の `mock` である。生成は `go:generate` で行ってコミットし、CI で生成し直して差分が無いことを確かめる。生成コードを手で直さない。CI では、コミットの前の七つの検査に加えて `go tool govulncheck ./...` を走らせる。テストを build tag で分けず、`go test ./...` で全部が走るようにする。Pull Request では、変えた行だけを `gremlins` で壊し、テストが気づかない所を挙げる。比べる branch との差分が要るので、履歴を全部取得する。
