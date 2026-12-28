# package の木と import の向き

戦術的 DDD と CQRS で作る Go の repository に勧める構成である。置き場を決めると、そのコードが import してよい相手も決まり、守れているかを機械で確かめられる。

これは出発点で、各 repository が自分の事情に合わせて育てる。既に決まった構成があれば、そちらに従う。構成を変えたら、表と [検査](tooling.md#構成に合わせた検査) も一緒に変える。

## 木

確定した業務文脈を `{context}`、集約を `{aggregate}`、単純なパターンの手順を `{procedure}`、別々に起動するプロセス（API、Outbox の中継、配信のワーカー）を配備単位 `{deploy}` とする。directory は責務が実在するときだけ作る。

```text
{deploy}/
├── cmd/{binary}/                  main と run
└── internal/
    ├── app/                       組み立て（Deps、NewMux）
    ├── {目的}/                    その配備単位だけが使う横断（auth など）
    ├── external/{相手}/           外部サービスを呼ぶ実装
    └── {context}/
        ├── {aggregate}/
        │   ├── domain/            集約、状態の型、イベント、永続化ポート、エラー
        │   │   └── vo/            その集約の値オブジェクト
        │   ├── usecase/command/   集約を変える usecase
        │   ├── usecase/query/     読み取りのポート、リードモデル、読み取りの usecase
        │   ├── repository/        永続化ポートの実装。marshaller/ と sqlcgen/ を持つ
        │   ├── query/             読み取りのポートの実装。sqlcgen/ を持つ
        │   └── handler/           入口（RPC、受信境界、巡回）
        ├── {procedure}/
        │   ├── domain/vo/         その手順の値オブジェクト
        │   ├── usecase/           手順と、手順が所有するポート
        │   ├── repository/        手順のポートの実装
        │   └── handler/           入口
        └── orchestration/
            └── usecase/command/   同じ時点で二つ以上の集約へ書くと決まった command
internal/                          二つ以上の配備単位が使うもの
├── crosscutting/{目的}/           errors、log、clock、idgen、tx、rdb、config、dockertest、integrationtest
├── shared/vo/                     二つ以上の集約か配備単位が使う値オブジェクト
└── contracts/{message}/           配備単位の間のメッセージ
gen/                               proto から生成したコード
proto/                             proto の定義
db/                                migrations/ と、sqlc に渡す query/
tools/                             この repository の検査
```

テストだけが使う置き場は三つである。Builder は組み立てる対象の実装の直下の `builders/` に、mock は interface を所有する package の直下の `mock/` に、テストが全行を読む SQL の生成先は集約の直下の `testsqlcgen/` に置く。

## import してよい相手

この構成にするなら、相手を次の表に限る。`_test.go` は、この表の対象にしない。「自分の」は同じ集約か同じ手順の中を指す。

| 置き場 | 業務のコード | `internal/` と生成コード |
|---|---|---|
| `domain/vo` | — | `errors`、`shared/vo` |
| `domain` | 自分の `domain/vo` | `errors`、`shared/vo` |
| `usecase/command` | 自分の `domain`、`domain/vo` | `tx`、`errors`、`idgen`、`shared/vo` |
| `orchestration` の command | 同じ文脈の `domain`、`domain/vo` | `tx`、`errors`、`idgen`、`shared/vo` |
| `usecase/query` | 同じ文脈の `domain/vo` | `errors`、`shared/vo` |
| `repository` | 自分の `domain`、`domain/vo`、手順なら自分の `usecase` | `rdb`、`clock`、`idgen`、`errors`、`shared/vo`、`contracts`、自分の `marshaller` と `sqlcgen` |
| `query` | 自分の `usecase/query`、同じ文脈の `domain/vo` | `rdb`、`errors`、`shared/vo`、自分の `sqlcgen` |
| 手順の `usecase` | 同じ文脈の `domain/vo` | `tx`、`errors`、`idgen`、`log`、`shared/vo`、`contracts` |
| `handler` | 同じ文脈の `usecase/command`、`usecase/query`、手順の `usecase`、`domain/vo`、`{目的}` | `clock`、`errors`、`log`、`shared/vo`、`contracts`、`gen` |
| `external` | ポートを持つ `usecase` か `{目的}`、`domain/vo` | `errors`、`log`、`shared/vo`、`contracts` |
| `{目的}` | — | `crosscutting`、`shared/vo`、`gen` |
| `app`、`cmd` | すべて | すべて |
| `crosscutting` | — | `crosscutting` |
| `shared/vo` | — | `errors`、`shared/vo` |
| `contracts` | — | `errors`、`shared/vo` |

この表は、次の四つから導いた。置き場を足すときや変えるときも、ここから決める。

- **集約に触れるのは、集約を変える側だけである。** `usecase/command` は `domain` を使い、`usecase/query`、`query`、`handler` は値オブジェクトだけを使う。読み取りが集約を復元すると、表示の都合で集約に取り出しの関数が増える。入口が集約を持つと、判断が入口へ漏れる。
- **書く側は、読む側を使わない。** コマンドの判断に要る材料は、`domain` の永続化ポートの Find が集める。表示のための読み取りで判断すると、その事実がコミットまで変わらないことを保てない。
- **実装を知るのは、組み立てだけである。** `repository`、`query`、`external` を import するのは `app` と `cmd` に限る。ほかは、使う側が所有するポートだけを知る。
- **配備単位は、互いの業務のコードを使わない。** Go の `internal` の決まりで、コンパイラが止める。協調するときは、`contracts` のメッセージか、相手が公開する入口を通す。

## 分け方の理由

**値オブジェクトだけを `domain/vo` に分ける。** 読む側と入口が、集約に触れずに値を使えるようにするためである。集約、状態、イベント、永続化ポートは、一つの package に置く。分けると、イベントの生成関数を公開することになり、コマンドの外からイベントを作れてしまう。

**二つ以上の集約が判断に使う値は `shared/vo` に置く。** 一つの集約に置くと、別の集約がその `domain/vo` を import することになる。読む側が一覧に出すためだけに使う値は、移さずに `domain/vo` から使う。

**配備単位が一つしか無くても、同じ木にする。** プロセスを足すときに、木を組み替えずに済む。

## 名前

- package の名前は directory の末尾と一致させる。一つのファイルで衝突したら、呼び手の import の別名（`loandomain`、`loanvo`）で解く。
- `common`、`util`、`helpers`、`types` のように、責務を定めない置き場を作らない。
- `{context}` と `{aggregate}` が同じ英名になったら、集約の名前が決まりの置き場に沿うかを確かめる。沿っていれば、重ねたままにする。
- 循環を、interface の複製や、別の package の型を名前だけ出し直す中継の package で隠さない。
