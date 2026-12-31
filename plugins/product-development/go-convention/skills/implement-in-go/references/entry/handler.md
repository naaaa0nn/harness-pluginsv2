# RPC、受信境界、ワーカーの入口を Go で書く

**入口は変換と保護に徹し、業務の可否は内側の層に任せる。保護の設定が無ければ要求を拒む。** エラーの翻訳とログ出力は最外層に集める。

この資料で作るのは、RPC や HTTP の操作、受信境界、ワーカーの巡回のいずれか一つと、それを動かす interceptor の順序、`main`、`run`、組み立ての関数である。本番と同じ組み立てを通すテストを先に書き、失敗を確かめてから実装し、同じテストを通す。

対象の repository で決まっている書き方があれば、それを優先する（[推奨の適用基準](../../../../internal/using-recommendations/SKILL.md)）。[蔵書を借りる RPC](../../assets/examples/api/internal/handler/lending/lending.go)と[サーバーの組み立て](../../assets/examples/api/internal/app/server.go)は Connect v1 で書いている。着手前に API の応答と保護契約を確認する。保護契約は主体の要否と、利用上限の単位・値・配置を定める。ほかのプロトコルでは、interceptor を middleware に、Code をそのプロトコルの結果の種類に読み替える。

## 1. 入口は判断せず、変換して渡し、そのまま返す

**handler は主体を取得し、`dto` で要求を usecase の入力に変換する。usecase を一つ呼び、エラーは `return nil, err` で返す。** handler ごとに `errors.Is` で判定して `connect.NewError` を作ると、同じ拒否が別の Code になる。最外層の interceptor が応答への変換とログ出力を一度だけ行う。handler は欠けた値を既定値に丸めず、判断の時刻は[時計](../crosscutting/contracts-overview.md#2-忘れたら動くのでなく止まる)から一度取る。

`dto` package には、生成型が無い JSON の API の struct を除き、要求と応答を変換する純粋関数 `<元>To<先>` だけを置く。結果が sum type なら、具象型ごとに `case` を書く[型 switch](../code/tooling.md#型の漏れと検証していない値を止める)で変換する。通信形式には proto の生成型を使い、同じ項目の struct は作らない。struct を `dto` に置くのは生成型が無い JSON の API に限る。RPC ごとに応答を変える必要があれば、理由コードを持つ具体エラーの定義を変更するか、API の仕様を変更するか、RPC ごとの応答の例外を理由とともに[対応表](../failures/errors.md#4-応答とログは一つの判定から作る)に追加する。

- **巡回**：集約を変える command を使う巡回では、ワーカーが時刻を一度取得し、query で候補を選び、候補ごとに command を呼ぶ。個別の失敗への対処とログ出力もワーカーが担う。集約を使わない手順なら、ワーカーは `Execute` を一度呼び、処理結果の要約をログに記録する。
- **受信境界**：受信処理は、メッセージを `contracts` が定める型に変換し、集約を使わない usecase の手順を呼ぶ。受け取りの確定と再処理は[処理契約](../crosscutting/contracts-overview.md#3-分からないことを成功とも失敗とも言わない)に従い、コミット結果が不明なメッセージに対して取った対応を記録する。

## 2. 保護は、忘れたら拒む

**interceptor は認可方針の表から Procedure ごとの方針を取得する。方針のない Procedure が登録されていれば[起動に失敗させる](../../assets/examples/api/internal/handler/lending/authorize.go)。実行時にも方針のない Procedure への要求を拒む。** handler に書く形では、新しい RPC で書き忘れても、誰でも呼べるまま動く。主体は一度だけ解決して ctx に載せる。Authorization ヘッダーは、認証側が所有する `TokenVerifier` で検証する。認可方針の表が決めるのは、どの主体が Procedure を呼び出せるかだけである。見せてよいかは Query が、操作を成立させてよいかはドメインのコマンドが、引数で受け取った主体から決める。コマンドの認可判定に使う事実は、usecase が変更と同じ `Run` の中で読む。RPC を追加するたびに認可方針も登録する。

**認証より前に、読み取り上限を適用する。** Connect v1 の unary は、interceptor が動く前に本文を読むので、認証の interceptor だけでは守れない。HTTP サーバーと Connect の両方に置く。

- サーバー：`ReadHeaderTimeout`、`ReadTimeout`、`MaxHeaderBytes`。
- HTTP 本文の全体：mux を包む `http.MaxBytesHandler`。
- 展開後のメッセージ一件：`WithReadMaxBytes`。圧縮された小さな本文が、展開後に大きくなるのを止める。

ストリーミングでは、全体の量とメッセージ一件の上限を別々に決める。大きな正当な要求を受け付ける上限は Procedure ごとに決める。unary の上限は[サーバーの組み立て](../../assets/examples/api/internal/app/server.go)に、超えた時に認証へ届かないことの確かめ方は[そのテスト](../../assets/examples/api/internal/handler/lending/read_max_bytes_test.go)に示す。

**拒否した要求と panic も記録する。** 最外層の interceptor がログ出力とエラーの翻訳を担う。その内側に認証、認可、利用上限の interceptor をこの順に置く。主体の解決に使う資源にも上限が必要なら、その資源の利用上限だけを主体の解決より前に置く。内側が作った `connect.Error` にはこの規約で定める `errors.Kind` が無いため、最外層で「内部エラー」に翻訳する。panic は interceptor の中と、HTTP middleware の両方で回収する。Connect の本文処理で起きた panic は、interceptor に届かないからである。記録の形は [ログの書き方](../failures/logs.md) に従う。

## 3. 確かめる組み立てと、動かす組み立てを同じにする

**本番の `run` とテストが、同じ `NewMux(Deps)` を呼ぶ。** 別に作ると、認可の interceptor を本番だけ登録し忘れても気づけない。`Deps` に入れるのは、環境で変わる依存だけである。pool、時計、ID 生成器、外部との境界を担う実装（`TokenVerifier` など）、logger が該当する。

テストは handler の関数を直接呼ばず、`NewMux` を `httptest.NewServer` に載せ、生成したクライアントで呼ぶ。直接呼ぶと、interceptor の登録漏れと並びの逆転が見えない。主体は、トークンと差し替えた `TokenVerifier` で切り替える。捨てるのは、テストの速さである。業務の組み合わせはドメインのテストに任せる。[この層で確かめることと、ほかの層に任せること](../../../verify-in-go/SKILL.md#どのディレクトリで何をテストするか)に従い、[検査](../../../verify-in-go/SKILL.md#機械検査)を通す。

## 4. 引き受けた処理を、終わらせてから止まる

**`Shutdown` には中断されていない期限付きの ctx を別に用意し、サーバー、ワーカー、pool の順に止める。** シグナルで中断された ctx を渡すと、処理中の要求を待たずに終わる。pool を先に閉じると、終わりかけの処理が接続を失う。引き受けるのは、停止にかかる時間である。

`main` は、シグナルを ctx に変え、logger を作り、`run(ctx, logger)` を呼び、結果を一度記録して終了コードを決める。`os.Exit` は `defer` を実行しないので、`main` に `defer` を書かず、後始末は `run` に置く。`run` は、設定が欠けているか矛盾していれば起動しない。設定は `UnmarshalText` を持つ型で受ける。環境変数にするのは配備環境で変わる値だけで、業務ルールの数値は定数にする。接続や設定の読み込みは、失敗を返せない `init()` や package 変数の初期化式で行わない。goroutine は、止める条件と終了を待つ処理を書いてから起動する。依存先の一時的な停止では起動をやめず、その依存先を使う要求だけを「いまは利用できない」で断る。

## 止まるとき

公開する操作、入力、結果、失敗の種類、保護契約、業務判断を担う層やコンポーネントが未決なら、影響する入口の実装を保留する。テストから本番の組み立てを呼ぶための部品が足りないか、interceptor の置き換えが必要なら、認可方針の適用や interceptor の実行順序など、入口のテストで検証できない保証を依頼者に伝える。報告には、入口が呼ぶ処理、変換と主体の出どころ、認可方針と入口の組み立ての変更、観測した結果、入口のテストで検証する BDD シナリオの ID を書く。
