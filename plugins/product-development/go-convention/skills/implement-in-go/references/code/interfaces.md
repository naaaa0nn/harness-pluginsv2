# interface の置き場と、メソッドの名前と戻り値をそろえる

**interface は使う側の package に置き、名前と戻り値だけで、読むのか書くのかが分かるようにする。** どの集約を開いても同じ形なので、実装を読まずに呼べる。

## 置き場と名前

| 何の interface か | 置き場 | 名前の例 | 実装の置き場 |
|---|---|---|---|
| リポジトリ。集約を読み、変更を保存する | 集約の package（`domain/item`） | `item.Repository` | `repository` の `ItemRepository` |
| クエリサービス。見せる値を読む | 読む側の `usecase/query` | `ItemQueryService` | `query` |
| 集約を使わない手順のリポジトリ | 手順の `usecase/procedure/{手順}` | `OverdueNoticeRepository` | `repository` |
| 外部サービス | 呼ぶ `usecase` | `NoticePublisher` | `external/{相手}` |

**リポジトリの interface を集約の package に置くのは、保存する事実と、判断に要る事実を、集約が決めるからである。** クエリサービスを `usecase/query` に置くのは、返す値を決めるのが画面や API の都合で、集約ではないからである。集約の package に置くと、一覧の項目を足すたびに業務の package が変わる。

`ItemPort` のように、役目の分からない名前を付けない。集約の interface は、package の名前が集約を表すので `Repository` だけにする。実装は一つの package に集まるので、`ItemRepository`、`BorrowerRepository` と集約の名前を付ける。クエリサービスの実装は、interface と同じ名前にする。

- **呼ぶメソッドだけを定義し、実装は struct を返す。** 使わないメソッドの変更が波及しない。実装側に `var _ item.Repository = (*ItemRepository)(nil)` を書き、ずれをその場で止める。
- **振る舞いが一つで状態を持たなければ、`func` の型にする。**
- **例外は二つある。** 集約の sum type は集約の package が、時計やトランザクションのように全層が使う契約は[トランザクションの開始と参加](../crosscutting/start-and-join-transactions.md)や[操作の時刻と ID](../crosscutting/operation-time-and-id.md)を定める横断の package が持つ。

## メソッドの名前と戻り値

第1引数は `context.Context`、ID と条件は値オブジェクトで受ける。

| すること | 名前 | 戻り値 | 対象が無い時 |
|---|---|---|---|
| 一件を ID で読む | `FindByID` | `(Item, error)` | 「存在しない」の error か、未生成の集約に対する操作ならコマンドを持つ初期状態の型。[集約の復元](../model/aggregate-shape.md#リポジトリの-interface-と復元) |
| 一件をほかの条件で読む、判断の材料を読む、件数を読む | `Find<返すもの>`：`FindLatestReturn`、`FindBorrowedCount` | `(値, error)` | 「存在しない」の error か、初期状態の型。件数は0 |
| 複数を読む | `List<返すもの>`：`ListBorrowedItems` | `([]値, error)` | 空の slice |
| 集約に起きたことを保存する | `Apply<起きたこと>`：`ApplyLent`。対象は、引数のイベントの型で分かる | `error` | — |
| 設定など、今の値だけを保存する集約に必要な操作 | `Create`、`Update`、`Delete` | `error` | 更新と削除は、0件を error にする |

**取得は `Find` か `List` で始め、`Get` を使わない。** 一件か複数かが名前で決まり、対象が無い時の扱いも決まる。`Get` を混ぜると、二つの名前の違いを読み手が探すことになる。sqlc の query の名前もそろえる。proto の RPC の名前は、その API の規約に従う。

**作成、更新、削除は、原則として値を返さない。** 保存する値は、呼ぶ側がコマンドの結果としてすでに持っている。保存した側が別の値を返すと、どちらが正しいかを呼ぶ側が決めることになる。

- 保存する ID の発行元と時点は[操作の時刻と ID](../crosscutting/operation-time-and-id.md)に従う。
- **書き込む usecase の `Execute` も、error だけを返す。** 結果を見せるのは query である。捨てるのは、一度の呼び出しで結果まで表示できる手軽さで、画面はもう一度読む。
- **例外は、書き込んで初めて決まり、それが無いと呼ぶ側が次へ進めない値だけである。** 中継ワーカーがリースを取得する `Claim` は、取得したリースを返す。冪等キーの再送に前回の結果を返すと決めた操作も、その結果を返す。何を返すかの理由を、interface のコメントに書く。
- **巡回の `Execute` は、件数の要約を返してよい。** 複数のトランザクションの結果を数えた値で、保存した業務の値ではない。ワーカーがログに使う（[入口の資料](../entry/handler.md)）。

ドメインのコマンドは、この決まりの対象ではない。DB に書かず、次の状態やイベントを計算して返す純粋関数だからである。

## usecase

| 部分 | 形 |
|---|---|
| 型 | `<操作>Usecase`：`BorrowItemUsecase`、`ListMyItemsUsecase` |
| 生成 | `New<操作>Usecase` |
| 実行 | `Execute(ctx, <操作>Input) error`、巡回は `Execute(ctx, <操作>Input) (要約, error)`、読む側は `Execute(ctx, 条件) (リードモデル, error)` |
| 入力 | `<操作>Input`。フィールドは値オブジェクト。値が一つなら、struct にせずそのまま渡す |

コードは、[見本のプロジェクトの読み方](../../assets/examples/docs/実装の読み方.md#ファイルごとに示すこと)から層ごとにたどれる。
