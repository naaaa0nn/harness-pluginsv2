# 境界づけられたコンテキストごとに分け、import の向きを制限する

**業務のコードは、境界づけられたコンテキストごとに `internal/contexts/{context}/` へ置き、別のコンテキストのコードを import しない。** 同じ「蔵書」でも、貸出では「いま貸せるか」、購入では「いくらで買ったか」を指す。型や判断を共有すると、片方の決まりを変えた時に、もう片方の意味が黙って変わる。

**業務の package は、DB や通信に依存させない。** 依存させると、保存や通信の都合で業務の決まりが変わる。引き受けるのは、package と、似た interface が増えることである。業務判断を持たない小さなツールは、分けずに平らに置く。

戦術的 DDD と CQRS を採用する Go の構成例である。集約、業務イベント、CQRS のどれを使うかは[採用する条件](../model/patterns.md)で決める。導入先に決まった構成があれば、それを優先し、依存の表と[検査](tooling.md#構成に合わせた検査)を合わせる。

## ディレクトリ構成

境界づけられたコンテキストを `{context}`、集約を `{aggregate}`、集約を使わない手順を `{procedure}`、別々に起動するプロセス（API、Outbox の中継、配信のワーカー）を `{deploy}` とする。対応する責務があるディレクトリだけを作る。

```text
internal/
├── contexts/{context}/            境界づけられたコンテキスト
│   ├── domain/
│   │   ├── {aggregate}/           集約、状態の型、その集約だけのイベント、リポジトリの interface、エラー
│   │   │   └── vo/                その集約の値オブジェクト
│   │   ├── event/                 二つ以上の集約が使う業務イベント
│   │   └── vo/                    このコンテキストの、二つ以上の集約が使う値オブジェクト
│   ├── usecase/
│   │   ├── command/               一つの集約を変える usecase
│   │   ├── orchestration/         二つ以上の集約を、一つのトランザクションで使う usecase
│   │   ├── procedure/{procedure}/ 集約を使わない手順と、手順が使う interface
│   │   └── query/                 クエリサービスの interface、リードモデル、読み取りの usecase
│   ├── repository/                リポジトリの実装。marshaller/（行との変換）と sqlcgen/ を持つ
│   ├── query/                     クエリサービスの実装。sqlcgen/ を持つ
│   └── external/{相手}/           外部サービスを呼ぶ実装
├── shared/vo/                     どのコンテキストでも意味と条件が同じ値オブジェクト。ID など
├── crosscutting/{目的}/           横断的関心事。errors、failure、log、clock、idgen、tx、rdb、config、
│                                  dockertest、integrationtest。
│                                  トランザクションを ctx に入れる internal/txcontext も置く
└── contracts/{message}/           コンテキストの間、配備単位の間で渡すメッセージ
{deploy}/                          api、worker など
├── cmd/{binary}/                  main と run
└── internal/
    ├── app/                       組み立て（Deps、NewMux）
    ├── handler/{context}/         入口（RPC、受信境界、巡回）。dto/（要求・応答との変換）を持つ
    └── {目的}/                    その配備単位だけが使う横断（authn、interceptor など）
gen/                               proto から生成したコード
proto/                             proto の定義
db/                                migrations/ と、sqlc に渡す query/
tools/                             この repository の検査
```

`crosscutting` の下の `dockertest` と `integrationtest` は、テストだけが使う。業務のコードの側で、テストだけが使う置き場は三つである。Builder は組み立てる対象の実装の直下の `builders/` に、mock は interface を所有する package の直下の `mock/` に、テストが全行を読む SQL の生成先はコンテキストの直下の `testsqlcgen/` に置く。どこで何をテストするかは、[Go で検証する](../../../verify-in-go/SKILL.md#どのディレクトリで何をテストするか)にある。

`go:generate` から `go tool sqlc generate` を使い、生成先を `sqlcgen` にする。[mock が要る時](libraries.md#見本で使うツール)は `go tool mockgen` も使い、生成先を所有 package 直下の `mock` にする。

## 分け方の理由

### 業務のコードを、配備単位の下に置かない

**起動するプロセスを変えても残るコードは `internal/contexts/` に、プロセスごとに変わるコードは `{deploy}/` に置く。** 集約も usecase も、API から呼ばれてもワーカーから呼ばれても同じである。`api/` の下に置くと、ワーカーを足した時に、同じ決まりを複製するか、package の置き場を変えることになる。

`{deploy}/` に残るのは、入口、組み立て、プロトコルに依存する認証や記録である。引き受けるのは、一つの機能を直す時に、`internal/contexts/` と `{deploy}/` の二か所を開くことである。

### 別のコンテキストと、業務のロジックを共有しない

二つのコンテキストは、次のどちらかで連携する。

- **`internal/contracts/` のメッセージを渡す。** `shared/vo` の値はそのまま受け取り、ほかの値は、受け取った側が自分の型に変換する。
- **相手の API を呼ぶ。** 呼ぶ側の `external/{相手}` が、応答を自分の言葉に翻訳する。

**集約、状態、可否の判断、計算は共有しない。** 同じ名前でも、コンテキストごとに変わる理由が違うからである。

### どのコンテキストでも同じ値は `internal/shared/vo` に置く

**共有してよいのは、意味も、受け入れる条件も、どのコンテキストでも同じ値オブジェクトだけである。** 片方の都合で条件が変わりうるなら、形が同じでも、それぞれのコンテキストに書く。

| 値 | 置き場 | 理由 |
|---|---|---|
| `MemberID`、`ItemID` などの ID | `shared/vo` | 相手を指すだけで、業務の条件を持たない。メッセージにも、ほかのコンテキストの記録にも現れる |
| メールアドレス、通貨付きの金額など | 条件がどこでも同じなら `shared/vo` | 形式と計算が、業務でなく外の規格で決まる |

- ID は、使うコンテキストがまだ一つでも `shared/vo` に置く。ほかの値は、二つ目のコンテキストが要るまで、使うコンテキストの中に置く。
- `crosscutting` には置かない。時計やログは業務の言葉を知らないが、`MemberID` は業務の言葉だからである。ID を発行する仕組みは `crosscutting/idgen` に置く。
- `shared/` の下に作るのは `vo/` だけである。サービスやリポジトリを共有すると、コンテキストを分けた意味が無くなる。

引き受けるのは、`shared/vo` の値を変えると、すべてのコンテキストを確かめることになる点である。

**横断的関心事は、どのコンテキストからも使ってよい。** どの層が使えるかは、下の表が決める。エラーの種類、ログ、時計、ID の発行、トランザクションは業務の意味を持たず、どのコンテキストの決まりが変わっても変わらないからである。逆に `crosscutting` は、業務のコードを import できない。業務の判断が横断の名前で共有されるのを防ぐためである。

### 一つのトランザクションは、一つのコンテキストに収める

**一緒に成り立つべき変更が二つのコンテキストにまたがるなら、先にコンテキストの分け方を疑う。** いつも一緒に確定しなければならない決まりは、一つの業務の決まりだからである。同じ DB に置けば技術的にはできるが、二つのコンテキストを別々に変えられなくなる。

分け方が正しければ、変更と同じトランザクションでメッセージを Outbox に残し、相手はそれを受け取って自分のトランザクションで反映する。反映されるまでの間、二つの記録は食い違う。その間に何が起きてよいかは、業務の責任者が決める。

### 二つ以上の集約を使う操作は `orchestration` に置く

**`orchestration` は、コンテキストの中で、二つ以上の集約を一つのトランザクションで使う唯一の置き場である。** 特定の集約の下に置くと、その集約が相手を従えているように読める。どちらの集約の都合で直すべきかも分からなくなる。

`usecase/command` は、一つのファイルで一つの集約だけを使う。二つ目が要ると分かったら `orchestration` に置く。置き場を見るだけで、どの操作で集約どうしの整合とロックの順序を調べるべきかが分かる。

DDD では、一つのトランザクションで変える集約を一つにする指針がよく知られている。この規約は、同じコンテキストの中に限り、それを緩める。途中の状態を業務に見せず、取り消しの手順を作らずに済むからである。引き受けるのは、ロックする行が増え、同時の操作が待つことである。遅れて反映してよい変更なら、一つにまとめない。

`orchestration` も判断しない。一方の集約が返した業務イベントを、もう一方に渡すだけである。集約どうしは互いを import しない。

### 集約と値オブジェクトを分ける

- **集約、状態、イベント、リポジトリの interface は、一つの package に置く。** 分けるとイベントの生成関数を公開することになり、コマンドを通さずにイベントを作れる。
- **二つ以上の集約が使うイベントだけは、`domain/event` に置く。** 一方の集約に置くと、もう一方がその集約を import することになる。引き受けるのは、生成関数が公開になり、集約の外でもイベントを作れることである。本番で作るのは、集約のコマンドと、行から復元する `marshaller` だけに保つ。
- **値オブジェクトは `vo/` に分ける。** 読み取りと入口は、値だけを使い、集約の操作には触れない。
- **型は一つずつファイルに分ける。** `lent_at.go`、`due.go` のように、ファイルの名前を型の名前にする。`vo.go` にまとめると、値が増えるほど、どの条件がどの値のものかを探すことになる。

## パッケージごとに許可する import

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
- **書く側は、読む側を使わない。** 一覧のために読んだ値は、コミットまで保護されておらず、画面の絞り込みを変えただけで更新の結果も変わる。判断に使う事実は、リポジトリの `Find` で、コマンドのトランザクションの中で読む。
- **DB と外部サービスの実装を選ぶのは `app` と `cmd` だけである。** ほかの package は interface を使う。interface の持ち主は[置き場と名前](interfaces.md#置き場と名前)が決める。handler は、usecase の struct をそのまま持ってよい。差し替える相手ではないからである。
- **トランザクションを始めるのは usecase だけである。** `repository` と `query` は、`rdb` が ctx から取り出したものだけを使い、pool を持たない。途中の層が始めると、一緒に残すべき変更が別々にコミットされる。
- **変換は専用の純粋関数に集め、時計も ID も記録も使わず、可否も判定しない。** `marshaller` はドメインの値と DB の行の間を、`dto` は要求・応答と usecase の値の間を、両方向に変換する。要る値は呼ぶ側から受け取り、変換先の値を作れない時だけ error を返す。変換が一つか二つなら、package を分けず、使う側の純粋関数に置く。行からリードモデルへの変換は、`query` の中の純粋関数に置く。
- **handler は、一つのコンテキストだけを扱う。** 二つのコンテキストを一つの画面に見せるなら、画面から二つの API を呼ぶ。

表は、[`layers`](tooling.md#構成に合わせた検査)が検査する。人が覚えて守る表ではない。`tools/` の下は検査しないので、本番のコードから `tools/` を import することも止める。

## 名前

- package の名前は directory の末尾と一致させる。集約の package は `item`、`borrower` のように集約の名前になるので、`item.Item`、`item.Repository`、`item.ErrItemOnLoan` と読める。
- 一つのファイルで `vo` が衝突したら、`itemvo`、`borrowervo` の別名を付ける。`shared/vo` は、いつも `sharedvo` にし、共有の値だと読めるようにする。
- `common`、`util`、`helpers`、`types` のように、責務を定めない置き場を作らない。
- 循環依存を、interface の複製や、別 package の型を再公開するだけの package で隠さない。
