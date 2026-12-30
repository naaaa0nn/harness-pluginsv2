---
name: develop-handler
description: RPC や HTTP の操作、受信境界、ワーカーの巡回のいずれか一つを Go で実装する。本番と同じ組み立てを通すテストを先に書き、失敗を確かめてから実装し、同じテストを通す。interceptor の順序と main、run、組み立ての関数も定める。「この RPC を実装して」「interceptor を置いて」「main の組み立てを書いて」「API のテストを書いて」と言われたときに使う。
---

# develop-handler

**入口は判断を持たない。保護は、忘れたら通すのでなく拒む。** 入口が担うのは変換と保護だけで、業務の判断は usecase 以降の層に置く。エラーの応答への翻訳とログ出力は、最外層の一か所に置く。

対象の repository で決まっている書き方があれば、それを優先する（[推奨の適用基準](../../internal/using-recommendations/SKILL.md)）。[本を借りる RPC](references/example.md)は Connect v1 の例である。ほかのプロトコルでは、interceptor を middleware に、Code をそのプロトコルの結果の種類に読み替える。API の応答と保護契約（主体の要否、利用上限の単位、値、置き場）を先に確かめる。

## 1. 入口は判断せず、変換して渡し、そのまま返す

handler で `errors.Is` を見て `connect.NewError` を作るか、外に任せるか。**主体を得て、リクエストを `dto` で usecase の入力に変換し、usecase を一つ呼び、`return nil, err` で返す。** RPC ごとに書くと、同じ拒否が別の Code で返る。応答への変換と記録は、最も外側の interceptor が一度だけ行う。欠けた値を既定値に丸めず、判断の時刻は[時計](../apply-crosscutting-contracts/SKILL.md#2-忘れたら動くのでなく止まる)から一度取る。`dto` package は、要求と応答の両方向の `<元>To<先>` だけを持つ純粋関数で、結果が sum type なら、[型 switch で移す](references/example.md#dto)。proto の生成型がそのまま外の形なので、同じ項目の struct をもう一つ作らない。生成型が無い JSON の API だけ、`dto` が struct を持つ。捨てるのは、RPC ごとに応答を細かく変える自由である。変えたいなら、具体エラーか API の仕様を変えるか、[対応表の例外](../handle-errors/SKILL.md#4-応答とログは一つの判定から作る)に理由を書いて足す。

巡回と受信も入口なので、同じように薄く保つ。

- **巡回**：呼び出す usecase が command なら、ワーカーが時刻を一度取得し、query で候補を選び、一件ずつ command を呼ぶ。個別の失敗への対処とログ出力もワーカーが担う。集約を使わない手順なら、`Execute` を一度呼び、要約を記録する。
- **受信境界**：メッセージを `contracts` が定める型に変換し、集約を使わない手順を呼ぶ。受け取りの確定と再処理は[処理契約](../apply-crosscutting-contracts/SKILL.md#3-分からないことを成功とも失敗とも言わない)に従い、コミット結果が不明な件で採った扱いを記録する。

## 2. 保護は、忘れたら拒む

認可を handler の中で確かめるか、外で決めるか。**Procedure ごとの方針の表を interceptor が引く。登録した手続きが表に無ければ[起動時に落とし](references/example.md#handler)、呼ばれた時も拒む。** handler に書く形では、新しい RPC で書き忘れても、誰でも呼べるまま動く。主体は一度だけ解決して ctx に載せる。Authorization ヘッダーは、認証側が所有する `TokenVerifier` で検証する。表が決めるのは、入口をだれに開くかだけである。見せてよいかは Query が、操作を成立させてよいかはドメインのコマンドが、引数で受け取った主体から決める。コマンドの認可判定に使う事実は、usecase が変更と同じ `Run` の中で読む。引き受けるのは、RPC を足すたびに表も直すことである。

**認証より前に、読み取りの上限を効かせる。** Connect v1 の unary は、interceptor が動く前に本文を読むので、認証の interceptor だけでは守れない。HTTP サーバーと Connect の両方に置く。

- サーバー：`ReadHeaderTimeout`、`ReadTimeout`、`MaxHeaderBytes`。
- HTTP 本文の全体：mux を包む `http.MaxBytesHandler`。
- 展開後のメッセージ一件：`WithReadMaxBytes`。圧縮された小さな本文が、展開後に大きくなるのを止める。

ストリーミングでは、全体の量とメッセージ一件の上限を別々に決める。引き受けるのは、大きな正当な要求の上限を手続きごとに決める手間である。[組み立てとテスト](references/example.md#http-と-connect-v1-の読み取り上限)に従う。

**拒んだ要求も、panic も記録に残す。** interceptor は、ログ出力、認証、認可、利用上限の順に外側から並べる。エラーの翻訳も最外層で行う。主体の解決に使う資源にも上限が必要なら、その利用上限だけを主体の解決より前に置く。内側が作った `connect.Error` にはこの規約のエラー種別が無いため、最外層で「内部エラー」に翻訳する。panic は interceptor の中と、HTTP middleware の両方で回収する。Connect の本文処理で起きた panic は、interceptor に届かないからである。記録の形は [write-logs](../write-logs/SKILL.md) に従う。

## 3. 確かめる組み立てと、動かす組み立てを同じにする

テスト用に小さく組むか、本番の組み立てを通すか。**本番の `run` とテストが、同じ `NewMux(Deps)` を呼ぶ。** 別に作ると、認可の interceptor を本番だけ登録し忘れても気づけない。`Deps` に入れるのは、pool、時計、ID、外部の境界、logger のように、環境で変わるものだけである。

テストは handler の関数を直接呼ばず、`NewMux` を `httptest.NewServer` に載せ、生成したクライアントで呼ぶ。直接呼ぶと、interceptor の登録漏れと並びの逆転が見えない。主体は、トークンと差し替えた検証ポートで切り替える。捨てるのは、テストの速さである。業務の組み合わせはドメインのテストに任せる。[観測する結果](references/example.md#テストで観測する結果)と[テストの共通規約](../apply-go-test-convention/SKILL.md)に従い、[検査](../apply-go-test-convention/SKILL.md#機械検査)を通す。

## 4. 引き受けた処理を、終わらせてから止まる

シグナルで中断された ctx を `Shutdown` に渡すと、処理中の要求を待たずに終わる。**中断されていない、期限付きの別の ctx を渡し、サーバー、ワーカー、pool の順に止める。** pool を先に閉じると、終わりかけの処理が接続を失う。引き受けるのは、停止にかかる時間である。

`main` は、シグナルを ctx に変え、logger を作り、`run(ctx, logger)` を呼び、結果を一度記録して終了コードを決める。`os.Exit` は `defer` を実行しないので、`main` に `defer` を書かず、後始末は `run` に置く。`run` は、設定が欠けているか矛盾していれば起動しない。依存先の一時的な停止では起動をやめず、その依存先を使う要求だけを「いまは利用できない」で断る。

## 止まるとき

公開する操作、入力、結果、失敗の種類、保護契約、判断の持ち主が未決なら、影響する入口を保留する。本番の組み立てを呼ぶ部品が足りないか、interceptor の置き換えが要るなら、検証できない保証を添えて返す。報告には、入口が呼ぶ処理、変換と主体の出どころ、方針と組み立ての変更、観測した結果、担う BDD の ID を書く。
