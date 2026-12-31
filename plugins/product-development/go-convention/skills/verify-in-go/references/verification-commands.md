# Go での検証の構成

検証に使うツール、コマンド、実行時期を示す。ディレクトリごとに何を確かめるかは[ディレクトリごとのテスト](where-to-test.md)にある。既存の CI 構成に従う。足りない検証を CI に加えるのは、CI の変更も頼まれている時である。頼まれていなければ、加える候補と根拠を返す。

| 検証 | ツール | 書く場所 |
|---|---|---|
| 分岐の漏れ、検証していない値、依存の向き | `golangci-lint`、`closedtypes`、`layers` | `.golangci.yml`、`tools/` |
| 業務の判断 | `testing` と testify のテーブル駆動テスト | 集約の `domain` |
| 形式モデルとの一致 | 保存したトレースを `go test` で実行。[書き方](model-based-testing.md) | `domain`、`repository` |
| 操作の順序を変えても、不変条件が成り立つこと | rapid の `t.Repeat` | 同上。[書き方](stateful-pbt.md) |
| 保存、制約 | dockertest で起動した PostgreSQL。[作り方](database-tests.md) | `repository` |
| 同時更新、分離レベル、リトライ | PostgreSQL と同期点。[観測する結果](concurrency-tests.md) | 守りを選んだ `repository`、`usecase`、`tx` |
| 取得する条件と並び順 | 同上 | `query` |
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
| 生成物の差分 | `go generate ./... && git status --porcelain && test -z "$(git status --porcelain)"`（`git diff` は、新しく増えたファイルを見逃す） |
| 脆弱性 | `go tool govulncheck ./...` |
| テストの見逃し | `go tool gremlins unleash --diff <比較する ref> --fail-on=timed-out,errored`（重要な変更行に絞り、比較用の履歴を取得する） |

フォーマット違反のファイルを表示し、`gofmt -l` の失敗と非空の出力をどちらも CI の失敗にする。

```sh
unformatted=$(gofmt -l .) || exit 1
if [ -n "$unformatted" ]; then
    printf '%s\n' "$unformatted"
    exit 1
fi
```

| Gremlins v0.10.0 の終了コード | 判定 |
|---|---|
| 0 | コマンドの成功。`LIVED` と `NOT COVERED` は[個別に判断する](#ミューテーションテストの結果の確認) |
| 10、11、12 | 閾値未達（10・11）か `--fail-on` に指定したステータス（12） |
| 19 | 判定できた変異が無い |
| 20 | 差分にある Go ファイルが検査対象と一致しなかった。列挙されたファイルをすべて意図して除外していた場合は成功として扱う。ほかの場合は検査対象の指定を修正する。[unleash の終了コード](https://gremlins.dev/latest/usage/commands/unleash/#exit-codes) |

既知の脆弱性はコードが変わらなくても増えるため、`govulncheck` は定期実行する。

毎晩、PBT の試行回数を増やして実行する。`-rapid.checks` は、rapid を import した package でしか使えず、ほかの package に渡すとエラーになる。そのため、対象の package を指定する。

```bash
go test -count=1 ./internal/contexts/lending/domain/item -rapid.checks=100000
```

失敗したら、rapid が縮めた操作列を残し、[モデルでの再生](stateful-pbt.md#反例が見つかったとき)から始める。

## ミューテーションテストの結果の確認

`LIVED` は変異を入れてもテストが通った箇所、`NOT COVERED` はどのテストも実行しなかった箇所を示す。時間切れは検出成功に数えない。実 DB を使う package の並列数は `--workers` で抑える。

現在の実装から期待結果を取ると、実装の誤りまでテストで固定してしまう。未検出の変異ごとに、根拠から期待結果を決める。

- 根拠が結果を決めている：欠けたケースを、[反例の基準](case-table.md#反例を-bdd-と追加テストに振り分ける基準)に従って足す。`--mutant <ID>` で同じ変異だけを再実行し、テストが失敗することを確かめる。
- どの根拠も結果を決めていない：テストを足さず、結果が分かれる場面を添えて、決める人へ返す。
- 変異を入れても外から見える結果が変わらない：同じ違反を防ぐ処理や制約（守り）が複数あるなら、**守りごとに、その守りだけで違反を防ぐ場面を用意し、その守りを外すとテストが失敗することを確かめる。** 守りを外してもテストが通るなら、その守りが違反を防いでいる証拠が無いからである。守りがそろった状態での結果も確かめる。引き受けるのは、守りを区別できる条件を用意する手間である。区別して試せない保証は未確認とする。条件を外してもどの場面でもテストが通り、その条件で守るべき決まりも無いと確かめた場合に限り、実装からその条件を削除する。

見つけた割合は目標にしない。文全体を削除する変異は使わないため、全変異を検出しても、ログ出力や通知の呼び出し漏れを検出できるとは限らない。その結果を観測するケースがあるかは、テストを読んで確かめる。
