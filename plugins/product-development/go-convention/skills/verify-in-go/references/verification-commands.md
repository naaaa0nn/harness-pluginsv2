# Go での検証の構成

検証に使うツール、コマンド、実行時期を示す。ディレクトリごとに何を確かめるかは[ディレクトリごとのテスト](where-to-test.md)にある。既存の CI 構成に従う。足りない検証を CI に加えるのは、CI の変更も頼まれている時である。頼まれていなければ、加える候補と根拠を返す。

| 検証 | ツール | 書く場所 |
|---|---|---|
| 分岐の漏れ、検証していない値、依存の向き | `golangci-lint`、`closedtypes`、`layers` | `.golangci.yml`、`tools/` |
| 業務の判断 | `testing` と testify のテーブル駆動テスト | 集約の `domain` |
| 形式モデルとの一致 | 保存したトレースを `go test` で実行。[書き方](model-based-testing.md) | `domain`、`repository` |
| 同時に動かした実行が、形式モデルで起こりうること | 記録を `quint verify` で照らす。[書き方](model-based-testing.md#同時に動かした実行の記録をモデルに照らす) | 競合を試す `usecase` |
| 操作の順序を変えても、不変条件が成り立つこと | rapid の `t.Repeat`。[書き方](stateful-pbt.md) | `domain`。DB を通すなら `usecase` |
| 外から届く入力の解釈 | 標準の `testing.F`。[書き方](fuzzing.md) | 外の入力を最初に受け取る関数の package |
| 保存、制約 | dockertest で起動した PostgreSQL。[作り方](database-tests.md) | `repository` |
| 同時更新、分離レベル、リトライ | PostgreSQL と同期点。[同時操作の観測](concurrency-tests.md)、[トランザクション管理の観測](test-transaction-manager.md) | 業務の決まりは `usecase`、業務によらない性質は `tx` |
| 取得する条件と並び順 | dockertest で起動した PostgreSQL | `query` |
| API のレスポンス、認可、エラーの変換 | 本番と同じ組み立てのサーバーを `httptest` で起動する | `handler` |
| データ競合 | `go test -race` | すべて |
| テストが検出できない欠陥 | Gremlins | 変更した行 |
| 既知の脆弱性 | `govulncheck` | module 全体 |

## いつ、何を実行するか

コードを書いている間は、変更した package だけを対象にする。

```bash
go vet ./internal/contexts/lending/...
go test -race -shuffle=on ./internal/contexts/lending/...
```

コミット前にはローカルで、下の CI ジョブ表の「静的検査」と「テスト」を CI と同じコマンドで通す。

Pull Request では下の CI ジョブ表にある検査の成否をマージ条件にする。

| job | コマンド |
|---|---|
| 静的検査 | 下記のフォーマット検査、`go mod tidy -diff`、`go vet ./...`、`golangci-lint run ./...`、`go tool closedtypes ./...`、`go tool layers ./...` |
| テスト | `go test -race -shuffle=on -count=1 ./...` |
| 生成物の差分 | `go generate ./... && git status --porcelain && test -z "$(git status --porcelain)"`（`git diff` は、新しく増えたファイルを見逃す）。生成物はコミットし、SQL や proto を更新したら再生成する。古い生成物を残すと、実装は古い型を使い続ける |
| トレースの再生成 | 形式モデルがある module では、[モデルから書き出し直し、Git にあるトレースと一致することを確かめる](model-based-testing.md) |
| 脆弱性 | `go tool govulncheck ./...` |
| テストの見逃し | `go tool gremlins unleash --diff <比較する ref> --fail-on=timed-out,errored`（重要な変更行に絞り、比較用の履歴を取得する）。[実行条件と結果の判定](mutation-results.md) |

フォーマット違反のファイルを表示し、`gofmt -l` の失敗と非空の出力をどちらも CI の失敗にする。

```sh
unformatted=$(gofmt -l .) || exit 1
if [ -n "$unformatted" ]; then
    printf '%s\n' "$unformatted"
    exit 1
fi
```

形式モデルと競合のテストがある module では、[実行記録をモデルに照らすスクリプト](../assets/examples/recorded-run-test.md)も、競合を扱うコードかモデルが変わったときと、毎晩の検査で走らせる。

既知の脆弱性はコードが変わらなくても増えるため、`govulncheck` は定期実行する。

毎晩、PBT の試行回数を増やして実行する。`-rapid.checks` は、rapid を import した package でしか使えず、ほかの package に渡すとエラーになる。そのため、対象の package を指定する。

```bash
go test -count=1 ./internal/contexts/lending/domain/borrower -rapid.checks=100000
```

失敗したら、rapid が縮めた操作列を残し、[モデルでの再生](handle-counterexamples.md)から始める。
