# パッケージごとに許可する import

「自分の」は同じ集約を指す。「値オブジェクト」は、`domain/{aggregate}/vo`、`domain/vo`、`shared/vo` を指す。業務のコードの相手は、`shared/vo` を除いて、**すべて同じコンテキストの中に限る。** `_test.go` は、この表の対象にしない。

| 置き場 | 業務のコード | 横断、契約、生成コード |
|---|---|---|
| `domain/vo` | `shared/vo` | `errors` |
| `domain/{aggregate}/vo` | `domain/vo`、`shared/vo` | `errors` |
| `domain/event` | `domain/vo`、`shared/vo` | `errors` |
| `domain/{aggregate}` | 自分の `vo`、`domain/event`、`domain/vo`、`shared/vo` | `errors` |
| `usecase/command` | `domain/{aggregate}`（一つのファイルが import するのは一つだけ）、値オブジェクト | `tx`、`errors`、`clock`、`idgen` |
| `usecase/orchestration` | `domain/{aggregate}`（いくつでも）、値オブジェクト | `tx`、`errors`、`clock`、`idgen` |
| `usecase/procedure/{procedure}` | 値オブジェクト | `tx`、`errors`、`failure`、`clock`、`idgen`、`log`、`contracts` |
| `usecase/query` | 値オブジェクト | `tx`、`errors` |
| `repository` | `repository/marshaller`、`domain/{aggregate}`（一つのファイルで一つだけ）、`domain/event`、値オブジェクト、`usecase/procedure` | `rdb`、`clock`、`idgen`、`errors`、`contracts`、`repository/sqlcgen` |
| `repository/marshaller` | `domain/{aggregate}`（一つのファイルで一つだけ）、`domain/event`、値オブジェクト、`usecase/procedure` | `rdb`、`errors`、`contracts`、`repository/sqlcgen` |
| `query` | `usecase/query`、値オブジェクト | `rdb`、`errors`、`failure`、`log`、`query/sqlcgen` |
| `external/{相手}` | interface を定義する `usecase/command`、`orchestration`、`procedure`、値オブジェクト | `errors`、`log`、`contracts` |
| `handler/{context}` | `handler/{context}/dto`、すべての `usecase`、値オブジェクト | `{deploy}/internal/{目的}`、`clock`、`errors`、`failure`、`log`、`contracts`、`gen` |
| `handler/{context}/dto` | すべての `usecase`、値オブジェクト | `errors`、`contracts`、`gen` |
| `{deploy}/internal/{目的}` | `shared/vo` | ほかの `{目的}`、`tx` を除く `crosscutting`、`gen` |
| `app`、`cmd` | すべて（どのコンテキストも） | すべて。ただし、テスト用の置き場と `internal/txcontext` は除く |
| `crosscutting` | — | `crosscutting`。`internal/txcontext` は `tx` と `rdb` だけ |
| テスト用の置き場 | 同じコンテキストのすべて。`crosscutting` の下にあるものは、業務のコードを使わない | すべて |
| `contracts` | `shared/vo` | `errors` |
| `shared/vo` | — | `errors` |

- **`handler` が `clock` を使うのは、巡回の入口が、全件の対象を決める[基準の時刻](../crosscutting/operation-time-and-id.md)を開始時に取る時だけである。** RPC の入口は時刻を取らない。`layers` は、この二つを見分けない。
- **集約の型を使えるのは、集約を変える usecase、保存する `repository`、組み立ての `app` と `cmd` だけである。** 読み取りが集約を復元すると、表示の都合で集約に取り出しの関数が増える。入口が集約を持つと、判断が入口へ漏れる。
- **書く側は、読む側を使わない。** 判断に使う事実は、リポジトリの `Find` で、コマンドのトランザクションの中で読む。
- **DB と外部サービスの実装を選ぶのは `app` と `cmd` だけである。** ほかの package は interface を使う。interface の持ち主は[置き場と名前](interfaces.md#置き場と名前)が決める。handler は、usecase の struct をそのまま持ってよい。差し替える相手ではないからである。
- **トランザクションを始めるのは usecase だけである。** `repository` と `query` は、`rdb` が ctx から取り出したものだけを使い、pool を持たない。途中の層が始めると、一緒に残すべき変更が別々にコミットされる。

表は、[`layers`](tooling.md#構成に合わせた検査)が検査する。`tools/` の下は検査しないので、本番のコードから `tools/` を import することも止める。
