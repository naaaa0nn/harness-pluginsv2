# lint と同梱の検査で、Go が通す誤りを止める

例の module path は `example.com/library` である。検査に任せるかは、[コードだけから違反を一意に判定できるか](../../assets/examples/docs/静的検査.md#検査に任せるかの決め方)で決め、違反例と似た正例で設定を確かめる。

## `go.mod`

PATH や最新の version に任せず、ローカルと CI で使う Go と lint の version をそろえる。対象の Go version を明示し（例は `go 1.27`）、CI ではパッチ version まで指定する。

`go.mod` の `tool` に開発ツールの package を登録し、`require` にその module の version を記録する。登録したツールは `go tool <名前>` で実行する。本番の module に `replace` を残さない。

golangci-lint は公式の配布バイナリを Go と互換のある version に固定し、ローカルと CI で同じ `golangci-lint run` を使う。

```
module example.com/library

go 1.27

tool (
	example.com/library/tools/closedtypes
	example.com/library/tools/layers
	github.com/go-gremlins/gremlins/cmd/gremlins
	github.com/sqlc-dev/sqlc/cmd/sqlc
	golang.org/x/vuln/cmd/govulncheck
)
```

## `.golangci.yml`

リポジトリの直下に一つ置く。package ごとに持つと、コードを移動しただけで、それまで拒否された import が通ることがある。`enable-all` は使わず、必要な検査を明示する。ツールの更新で検査が増えるからである。

| 止めるもの | 検査 |
|---|---|
| 理由の無い `//nolint` | `nolintlint` |
| 握りつぶした失敗、`nil` と一緒に返す失敗 | `errcheck`、`nilerr`、`nilnil`、`nilnesserr`、`errorlint` |
| 途中で切れた DB の読み取りを全件と扱う | `rowserrcheck` |
| HTTP の応答本文を閉じ忘れ、接続を再利用できない | `bodyclose` |
| `context` の無い HTTP の要求が、期限で止まらない | `noctx` |
| 手書きの SQL で行やステートメントを閉じ忘れる | `sqlclosecheck`。手書きの取得処理がある場合に有効にする。v0.6.0 は [pgx v5 と pgxpool に対応](https://github.com/ryanrolds/sqlclosecheck/blob/v0.6.0/pkg/analyzer/defer_only.go)。`Err()` の呼び出しがあると閉じ忘れを見逃す場合もある |
| 構造体や配列のコピーに書き、原本が変わらない | `govet` の `unusedwrite` |
| OpenTelemetry の span を終了し忘れる | OpenTelemetry を使う場合に `spancheck` |
| `go.mod` と `go.sum` に依存の変更が反映されていない | CI の `go mod tidy -diff` |
| 外部の列挙の `switch` に未処理の値があり、`default` も無い | `exhaustive`。自分の[封じた値](type-leaks.md)と sum type は `closedtypes` と `gochecksumtype` が検査する |
| sum type の漏れ。`default` があっても止める | `gochecksumtype` |
| 層が知ってはいけない外部の package | `depguard` |
| 時刻と ID の直接の取得、`panic`、飛ばしたテスト、テストでの `time.Sleep` | `forbidigo` |
| テストが起こす goroutine での `t.Fatal` や `t.FailNow` | `go vet` の `testinggoroutine`。ヘルパーや他の package を経由する呼び出しはレビューで確かめる |
| usecase の外でのトランザクションの開始 | `forbidigo` が、pgx と `database/sql` の `Begin` の仲間を止める。`tx` の実装とテストの補助だけを除く。SQL の文字列で送る `BEGIN` と、自分の interface 越しの呼び出しは見つけられない。トランザクションを ctx に入れる `txcontext` は、コンパイラと `layers` が、`tx` と `rdb` 以外からの import を止める |
| 注入していない logger、値を埋め込んだメッセージ | `sloglint` |
| struct に持たせた `context.Context` | `containedctx` |
| 値レシーバへの代入、`time.Duration` 同士の乗算 | `revive`、`durationcheck` |
| 必ず通るアサーション、別の goroutine の `require` | `testifylint` |
| `{pkg}_test` でないテストの package | `testpackage` |
| `t.Parallel()` の付け忘れ | `paralleltest` |

外部の大きな列挙では、個別の処理が不要な値を `default` にまとめられるよう、`exhaustive` の `default-signifies-exhaustive` を true にする。

新規 module の JSON 境界では `encoding/json/v2` を使う設定を勧める。既存 API は nil の slice の出力などが変わりうるため、互換性を確認できた箇所に import 禁止を適用する。

`nilerr` を `repository`、`query`、`usecase` に限るのは、handler などの入口では、数値への変換エラーなどを応答や判定結果に変換し、error の戻り値に `nil` を返す場合があるからである。生成したコードは、先頭の印を見て `golangci-lint` が外すので、path では外さない。

```yaml
version: "2"
linters:
  default: none
  enable: [govet, staticcheck, errcheck, unused, exhaustive, gochecksumtype, nilnil, nilnesserr, nilerr, forbidigo, depguard, bodyclose, noctx, errorlint, nolintlint, rowserrcheck, sloglint, testifylint, paralleltest, testpackage, containedctx, durationcheck, revive]
  # 手書きの SQL がある場合は sqlclosecheck、OpenTelemetry を使う場合は spancheck を enable に追加する。
  settings:
    govet:
      enable: [nilness, unusedwrite]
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
      exclude-functions: ["(io.ReadCloser).Close"] # 読むだけの本文は、閉じる時の失敗で結果が変わらない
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
        - pattern: ^time\.Sleep$
          msg: テストの順序は同期点で決める
        - pattern: ^uuid\.New
          msg: ID は idgen.Generator から得る
        - pattern: ^(pgx|pgxpool|sql)\.(\w+\.)?Begin(Tx|Func|TxFunc)?$
          msg: トランザクションは usecase が tx の Run か Read で始める
        - pattern: ^testing\.(T|B|TB|F|common)\.Skip(f|Now)?$
          msg: テストを飛ばさない
    depguard:
      rules:
        all:
          deny:
            - {pkg: math/rand$, desc: math/rand/v2 を使う}
            - {pkg: encoding/json$, desc: 新規の JSON 境界では encoding/json/v2 を使う}
        errors:
          files: ["$all", "!$test", "!**/internal/crosscutting/errors/**"]
          deny:
            - {pkg: errors$, desc: 失敗の種類を持つ errors package を使う}
        domain:
          files: ["**/domain/**", "**/internal/shared/vo/**", "!$test"]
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
            - {pkg: database/sql, desc: usecase は DB をリポジトリかクエリサービスの interface 越しに使う}
            - {pkg: github.com/jackc/pgx, desc: usecase は DB をリポジトリかクエリサービスの interface 越しに使う}
            - {pkg: connectrpc.com/connect, desc: usecase は入口のプロトコルを知らない}
            - {pkg: google.golang.org/protobuf, desc: usecase は入口のプロトコルを知らない}
        command:
          files: ["**/usecase/command/**", "**/usecase/orchestration/**", "!$test"]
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
      - {path-except: '(_test\.go$|/builders/|internal/crosscutting/(dockertest|integrationtest)/)', linters: [forbidigo], text: 'テストの順序は同期点で決める'}
      # テストと、テストだけが使う package
      - {path: '(_test\.go$|/builders/|internal/crosscutting/(dockertest|integrationtest)/)', linters: [forbidigo], text: '^use of `(fmt|log|slog|panic|time\.(Now|Since|Until)|uuid)'}
      - {path: '(_test\.go$|/builders/|internal/crosscutting/(dockertest|integrationtest)/)', linters: [bodyclose, noctx]}
      - {path: _test\.go$, linters: [errcheck], text: ^Error return value is not checked, source: '^([^,]|,[^ ]|, [^_])*\.\('} # 一つの値で受ける型アサーション
      - {path: 'internal/crosscutting/(tx|dockertest|integrationtest)/', linters: [forbidigo], text: 'tx の Run か Read で始める'}
      - {path: internal/crosscutting/clock/, linters: [forbidigo], text: '^use of `time'}
      - {path: internal/crosscutting/idgen/, linters: [forbidigo], text: '^use of `uuid'}
      - {path-except: '/(repository|query|usecase)/', linters: [nilerr]}
formatters:
  enable: [gofmt, goimports]
  settings:
    goimports:
      local-prefixes: [example.com/library]
```

## 型の漏れの検査

`closedtypes` は、既存の lint が扱わない漏れを検査する。[ソース](../../assets/examples/tools/closedtypes/main.go)のある directory の `.go` をすべて、対象の module の `tools/closedtypes/` にコピーし、`go get golang.org/x/tools` で依存を足して、`go tool closedtypes ./...` で走らせる。止めるもの、止めない書き方、見つけられないものは、[型の漏れと、検証していない値を止める](type-leaks.md)にある。

## 構成に合わせた検査

`layers` は、パッケージの配置から、コンテキスト、層、集約を読み取り、import 制約を検査する。[勧める構成](package-layout.md)で[パッケージごとに許可する import の表](allowed-imports.md)は、同梱ソースの変数 `allowed` に記述済みである。勧める構成のまま集約や境界づけられたコンテキストを追加する場合は検査コードの修正は不要で、パッケージの配置規則を変える場合は `allowed` と、パッケージパスを分類する関数 `locate` を修正する。[ソース](../../assets/examples/tools/layers/main.go)を `tools/layers/` にコピーし、`go tool layers ./...` で走らせる。

`internal/crosscutting/` に package を足す時は、同梱ソースの変数 `crosscutting` に名前を足し、使ってよい置き場の `allowed` の行にも足す。足さなければ、`layers` はその package を「木に無い置き場」と診断する。テストだけが使う package なら、どちらでもなく、関数 `shared` が `dockertest` と `integrationtest` を並べている所に足す。

**導入したら、実際の業務の package に禁止した import を一つ置き、検出されることを確かめてから戻す。** `locate` の分類が実際のパッケージ配置と合わなければ、禁止した import を見逃すことがある。`layers` は、分類できない package に「木に無い置き場」と診断を出す。この診断が出たら除外を足さず、パッケージの配置と `locate` の分類を、導入先が採用した配置規則に合わせる。

| 止めるもの | 例 |
|---|---|
| 別のコンテキストのコードを使う | `contexts/lending` が `contexts/billing` を、`handler/lending` が `contexts/billing` を import する。`crosscutting`、`contracts`、`shared/vo` は、コンテキストを問わず、`allowed` が許す層から使える |
| 横断の package が、業務を知る | `crosscutting/clock` が `contexts/lending/domain/vo` か `shared/vo` を import する |
| 一つの集約だけを扱う置き場で、二つの集約を使う | `usecase/command` か `repository` の一つのファイルが、`domain/loan` と `domain/book` を import する。`usecase/orchestration` では使える |
| 読む側と入口が、集約に触れる | `query` が `domain/loan` を import する |
| 書く側が、読む側を使う | `usecase/command` が `usecase/query` を import する |
| 変換が、時計や記録を使う | `repository/marshaller` が `clock` を、`handler/dto` が `log` を import する |
| usecase と組み立ての外が、トランザクションを始める | `query` や `api/internal/auth` が `tx` を import する |
| 組み立ての外が、実装を知る | `handler` が `repository` を import する |
| 集約が、別の集約を使う | `domain/loan` が `domain/book` を import する |
| 業務のロジックを共有する | `shared/vo` が `contexts/lending/domain/loan` を import する。`internal/shared/rule` を作る |
| 木に無い置き場 | `contexts/lending/model`、`internal/common`、`api/internal/lending/loan/domain`。名前だけが同じ `internal/app/extra` や `scratch/cmd/x/y` も止める |
| 検査しない `tools/` を通って境界を越える | `crosscutting/clock` が `tools/bridge` を import する |

外部 package への依存は `depguard` で検査する。間接の import と `_test.go` は対象外とする。SQL で別のコンテキストの表を読むことと、同じ package の二つのファイルに分けて二つの集約を使うことは、import に現れないので見つけられない。

違反を書いて検査を試す手順、止まらないもの、例外の足し方は、見本の[静的検査](../../assets/examples/docs/静的検査.md)にある。
