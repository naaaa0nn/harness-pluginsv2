# Go での検証の構成

どの検証を、どの道具とコマンドで、いつ実行するかの提案である。プロジェクトに CI の構成があれば、それに従い、足りない検証だけを加える。

| 検証 | 道具 | 書く場所 |
|---|---|---|
| 分岐の漏れ、検証していない値、依存の向き | `golangci-lint`、`closedtypes`、`layers` | `.golangci.yml`、`tools/` |
| 業務の判断 | `testing` と testify のテーブル駆動テスト | 集約の `domain` |
| 操作の順序を変えても、不変条件が成り立つこと | rapid の `t.Repeat` | 同上。[書き方](stateful-pbt.md) |
| 保存、制約、同時更新 | dockertest で起動した PostgreSQL | `repository`、`usecase` |
| 取得する条件と並び順 | 同上 | `query` |
| API のレスポンス、認可、エラーの変換 | 本番と同じ組み立てのサーバーを `httptest` で起動する | `handler` |
| データ競合 | `go test -race` | すべて |
| テストが検出できない欠陥 | Gremlins | 変更した行 |
| 既知の脆弱性 | `govulncheck` | module 全体 |

## いつ、何を実行するか

コードを書いている間は、変更した package だけを対象にする。

```bash
go vet ./api/internal/lending/loan/...
go test -shuffle=on ./api/internal/lending/loan/...
```

Pull Request では、次の四つを別々の job にして、並列に実行する。どれかが失敗したら、マージできないようにする。

| job | コマンド |
|---|---|
| 静的検査 | `gofmt -l .`、`go tool goimports`、`go vet ./...`、`golangci-lint`、`closedtypes`、`layers` |
| テスト | `go test -race -shuffle=on -count=1 ./...` |
| 脆弱性 | `go tool govulncheck ./...` |
| テストの見逃し | `go tool gremlins unleash --diff <比べる branch>` |

Gremlins は、見逃しがあっても終了コード 0 で終わる。`LIVED` と `NOT COVERED` の一覧を Pull Request に載せ、[一つずつ判断する](../SKILL.md#変えた行を壊してテストが気づくかを確かめる)。

毎晩、PBT の試行回数を増やして実行する。`-rapid.checks` は、rapid を import した package でしか使えず、ほかの package に渡すとエラーになる。そのため、対象の package を指定する。

```bash
go test -count=1 ./api/internal/lending/loan/domain -rapid.checks=100000
```

失敗したら、rapid が表示した最小の操作列を、テーブル駆動テストの一行として加える。
