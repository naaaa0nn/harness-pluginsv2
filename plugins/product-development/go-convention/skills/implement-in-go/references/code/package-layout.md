# 責務ごとに package を分け、import の向きを制限する

戦術的 DDD と CQRS を採用する Go の構成例である。導入先の構成に合わせて依存の表と[検査](tooling.md#構成に合わせた検査)を調整する。

## ディレクトリ構成

確定した業務文脈を `{context}`、集約を `{aggregate}`、集約を使わない手順を `{procedure}`、別々に起動するプロセス（API、Outbox の中継、配信のワーカー）を `{deploy}` とする。対応する責務があるディレクトリだけを作る。

```text
{deploy}/
├── cmd/{binary}/                  main と run
└── internal/
    ├── app/                       組み立て（Deps、NewMux）
    ├── {目的}/                    その配備単位だけが使う横断（auth など）
    ├── external/{相手}/           外部サービスを呼ぶ実装
    └── {context}/
        ├── {aggregate}/
        │   ├── domain/            集約、状態の型、イベント、リポジトリの interface、エラー
        │   │   └── vo/            その集約の値オブジェクト
        │   ├── usecase/command/   集約を変える usecase
        │   ├── usecase/query/     クエリサービスの interface、リードモデル、読み取りの usecase
        │   ├── repository/        リポジトリの実装。marshaller/（行との変換）と sqlcgen/ を持つ
        │   ├── query/             クエリサービスの実装。sqlcgen/ を持つ
        │   └── handler/           入口（RPC、受信境界、巡回）。dto/（要求・応答との変換）を持つ
        ├── {procedure}/
        │   ├── domain/vo/         その手順の値オブジェクト
        │   ├── usecase/           手順と、手順が使うリポジトリと外部サービスの interface
        │   ├── repository/        手順のリポジトリの実装。marshaller/ と sqlcgen/ を持つ
        │   └── handler/           入口。dto/ を持つ
        └── orchestration/
            └── usecase/command/   二つ以上の集約を、一つのトランザクションで使う command
internal/                          二つ以上の配備単位が使うもの
├── crosscutting/{目的}/           errors、failure、log、clock、idgen、tx、rdb、config、dockertest、integrationtest。
│                                  トランザクションを ctx に入れる internal/txcontext も置く
├── shared/vo/                     二つ以上の集約か配備単位が使う値オブジェクト
└── contracts/{message}/           配備単位の間のメッセージ
gen/                               proto から生成したコード
proto/                             proto の定義
db/                                migrations/ と、sqlc に渡す query/
tools/                             この repository の検査
```

どのディレクトリで何をテストするかは、[Go で検証する](../../../verify-in-go/SKILL.md#どのディレクトリで何をテストするか)にある。テストだけが使う置き場は三つである。Builder は組み立てる対象の実装の直下の `builders/` に、mock は interface を所有する package の直下の `mock/` に、テストが全行を読む SQL の生成先は集約の直下の `testsqlcgen/` に置く。

## パッケージごとに許可する import

この構成にするなら、相手を次の表に限る。`_test.go` は、この表の対象にしない。「自分の」は同じ集約か同じ手順の中を指す。

| 置き場 | 業務のコード | `internal/` と生成コード |
|---|---|---|
| `domain/vo` | — | `errors`、`shared/vo` |
| `domain` | 自分の `domain/vo` | `errors`、`shared/vo` |
| `usecase/command` | 自分の `domain`、`domain/vo` | `tx`、`errors`、`idgen`、`shared/vo` |
| `orchestration` の command | 同じ配備単位の `domain`、`domain/vo`（別の文脈も含む） | `tx`、`errors`、`idgen`、`shared/vo` |
| `usecase/query` | 同じ文脈の `domain/vo` | `tx`、`errors`、`shared/vo` |
| `repository` | 自分の `repository/marshaller`、`domain`、`domain/vo`、手順なら自分の `usecase` | `rdb`、`clock`、`idgen`、`errors`、`shared/vo`、`contracts`、自分の `sqlcgen` |
| `repository/marshaller` | 自分の `domain`、`domain/vo`、手順なら自分の `usecase` | `rdb`、`errors`、`shared/vo`、`contracts`、自分の `sqlcgen` |
| `query` | 自分の `usecase/query`、同じ文脈の `domain/vo` | `rdb`、`errors`、`failure`、`log`、`shared/vo`、自分の `sqlcgen` |
| 手順の `usecase` | 同じ文脈の `domain/vo` | `tx`、`errors`、`failure`、`idgen`、`log`、`shared/vo`、`contracts` |
| `handler` | 自分の `handler/dto`、同じ文脈の `usecase/command`、`orchestration` の command、`usecase/query`、手順の `usecase`、`domain/vo`、配備単位の `internal/{目的}` | `clock`、`errors`、`failure`、`log`、`shared/vo`、`contracts`、`gen` |
| `handler/dto` | 同じ文脈の `usecase/command`、`orchestration` の command、`usecase/query`、手順の `usecase`、`domain/vo` | `errors`、`shared/vo`、`contracts`、`gen` |
| `external` | interface を定義する `usecase/command`、`orchestration` の command、手順の `usecase`、配備単位の `internal/{目的}`、`domain/vo` | `errors`、`log`、`shared/vo`、`contracts` |
| 配備単位の `internal/{目的}` | — | `tx` を除く `crosscutting`、`shared/vo`、`gen` |
| `app`、`cmd` | すべて | すべて |
| `crosscutting` | — | `crosscutting`。`internal/txcontext` は `tx` と `rdb` だけ |
| `shared/vo` | — | `errors`、`shared/vo` |
| `contracts` | — | `errors`、`shared/vo` |

- **集約の型に依存できるのは、集約の更新を担う package と、具象実装を組み立てる `app` と `cmd` に限る。** `usecase/command` は `domain` を使い、`usecase/query`、`query`、`handler` は値オブジェクトだけを使う。読み取りが集約を復元すると、表示の都合で集約に取り出しの関数が増える。入口が集約を持つと、判断が入口へ漏れる。
- **書く側は、読む側を使わない。** コマンドの判断に必要な事実は、`domain` のリポジトリの `Find` で取得する。判断に使う事実は、コマンドのトランザクションでコミットまで保護する。
- **具象実装を組み立てるのは `app` と `cmd` だけである。** `repository`、`query`、`external` の import はこの二つに限る。他のパッケージは、呼び出し側が定義する interface を使う。
- **トランザクションを始めるのは usecase だけである。** `tx` を import できるのは `usecase` と実装を組み立てる `app` と `cmd` に限る。`repository` と `query` は、`rdb` が ctx から取り出したものだけを使い、pool を持たない。
- **変換は、時計も ID も記録も使わない。** `marshaller` と `dto` は `clock`、`idgen`、`log` を import できない。要る値は、呼ぶ側が渡す。行からリードモデルへの変換は `query` の中の純粋関数に置く。行を読んで別の形に変換することが `query` の仕事のほとんどなので、package は分けない。
- **一つの業務の操作で一緒に成り立つべき変更は、同じ DB にあるなら、業務文脈をまたいでも一つのトランザクションでコミットする。** 分けてコミットすると、間でクラッシュした時に片方だけが残る。始めるのは、その操作を持つ文脈の `orchestration` の command で、保存はそれぞれの集約のリポジトリが行う。結果整合性は、業務の責任者が不整合を引き受けると決めた時に選ぶ。いつも一緒に変わっているなら、文脈の分け方も疑う。
- **配備単位は、互いの業務のコードを使わない。** Go の `internal` の決まりで、コンパイラが止める。配備単位間で連携するときは、`contracts` のメッセージを使うか、相手の配備単位が公開する API を呼び出す。

## 分け方の理由

読み取りや入口で集約を import すると、集約の操作にも依存できてしまう。値オブジェクトだけを `domain/vo` に分ける。

集約とイベントを分けると、公開した生成関数からコマンドの外でもイベントを作れる。集約、状態、イベント、リポジトリの interface は一つの package に置く。

一つの集約に値を置くと、判断に同じ値を使う別の集約がその `domain/vo` に依存する。二つ以上の集約が判断に使う値は `shared/vo` に置く。読む側が一覧に出すためだけに使う値は、移動せずに `domain/vo` から使う。

配備単位の中だけで使う横断 package と値オブジェクトは、その配備単位の `internal/crosscutting/` と `internal/shared/vo/` に置ける。複数の配備単位が使うようになった package はルートの `internal/` に移動する。import 制約の検査 `layers` は、どちらの置き場にも同じ依存制限を適用する。

## 名前

- package の名前は directory の末尾と一致させる。一つのファイルで import する package の名前が衝突したら、そのファイルの import 宣言で別名（`itemdomain`、`itemvo`）を指定する。
- `common`、`util`、`helpers`、`types` のように、責務を定めない置き場を作らない。
- `{context}` と `{aggregate}` が同じ英名になったら、集約の名前が決まりの置き場に沿うかを確かめる。沿っていれば、重ねたままにする。
- 循環依存を interface の複製や、別 package の型を再公開するだけの中継 package で隠さない。
