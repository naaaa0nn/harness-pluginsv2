---
name: develop-handler
description: RPC や HTTP の操作、受信境界、ワーカーの巡回のいずれか一つを Go で実装する。本番と同じ組み立てを通すテストを先に書き、失敗を確かめてから実装し、同じテストを通す。interceptor の順序と main、run、組み立ての関数も定める。「この RPC を実装して」「interceptor を置いて」「main の組み立てを書いて」「API のテストを書いて」と言われたときに使う。
---

# develop-handler

**入口は変換と保護だけを担い、テストは本番と同じ組み立てを通す。** 業務の判断は usecase から先に置き、応答への翻訳と記録は一番外側の一か所に置く。

対象の repository で決まっている書き方があれば、それを優先する（[推奨の適用基準](../../internal/using-recommendations/SKILL.md)）。[本を借りる RPC](references/example.md)は Connect v1 の例である。ほかのプロトコルでは、interceptor を middleware に、Code をそのプロトコルの結果の種類に読み替える。API の応答と保護契約（主体の要否、利用上限の単位、値、置き場）を先に確かめる。

## 1. handler は分岐せず、エラーをそのまま返す

handler で `errors.Is` を見て `connect.NewError` を作るか、外に任せるか。**リクエストを値オブジェクトに変換し、usecase を一つ呼び、`return nil, err` で返す。** RPC ごとに書くと、同じ拒否が別の Code で返る。応答への変換と記録は、最も外側の interceptor が一度だけ行う。欠けた値を既定値に丸めず、判断の時刻は[時計](../apply-crosscutting-contracts/SKILL.md#6-時計と-id-は注入しtimenow-を本文に書かない)から一度取る。応答は `<元>To<先>` の関数で詰めるだけにする。捨てるのは、RPC ごとに応答を細かく変える自由である。変えたいなら、具体エラーか API の仕様を変える。

## 2. 認証より前に、読み取りの上限を効かせる

Connect v1 の unary は、interceptor が動く前に本文を読む。認証の interceptor があれば守れる、とはならない。**HTTP サーバーと Connect の両方に上限を置く。**

- サーバー：`ReadHeaderTimeout`、`ReadTimeout`、`MaxHeaderBytes`。
- HTTP 本文の全体：mux を包む `http.MaxBytesHandler`。
- 展開後のメッセージ一件：`WithReadMaxBytes`。圧縮された小さな本文が、展開後に大きくなるのを止める。

ストリーミングでは、全体の量とメッセージ一件の上限を別々に決める。引き受けるのは、大きな正当な要求の上限を手続きごとに決める手間である。[組み立てとテスト](references/example.md#http-と-connect-v1-の読み取り上限)に従う。

## 3. interceptor は、記録、認証、認可、利用上限の順に外から並べる

**認証に失敗した要求も記録できるよう、記録と翻訳を最も外に置く。** 主体の解決に使う資源にも上限が要るなら、その上限だけを解決の前に置く。内側が作った `connect.Error` は、分類不能として扱う。panic は interceptor の中と、HTTP middleware の両方で回収する。Connect の本文処理で起きた panic は、interceptor に届かないからである。記録の形は [write-logs](../write-logs/SKILL.md) に従う。

## 4. 認可は手続きの表で決め、表に無ければ拒む

handler の中で確かめるか、表で決めるか。**Procedure ごとの方針の表を interceptor が引き、載っていない手続きは拒む。** handler に書く形では、新しい RPC で書き忘れても、誰でも呼べるまま動く。主体は一度だけ解決して ctx に載せる。Authorization ヘッダーは、認証側が所有する `TokenVerifier` で検証する。主体と資源の持ち主が一致するかは、表では分からないので、その条件を持つ部品へ主体を渡す。引き受けるのは、RPC を足すたびに表も直すことである。

## 5. 組み立ては `NewMux` 一つにし、`main` には `defer` を書かない

**本番の `run` とテストが、同じ `NewMux(Deps)` を呼ぶ。** テスト用に別の組み立てを作ると、認可の interceptor を本番だけ登録し忘れても気づけない。`Deps` に入れるのは、pool、時計、ID、外部の境界、logger のように、環境で変わるものだけである。

`main` は、シグナルを ctx に変え、logger を作り、`run(ctx, logger)` を呼び、結果を一度記録して終了コードを決める。`os.Exit` は `defer` を実行しないので、後始末は `run` に置く。`run` は、設定が欠けていれば起動せず、依存先のエラーも翻訳して返す。

## 6. 停止は、サーバー、ワーカー、pool の順にする

シグナルで中断された ctx を `Shutdown` に渡すと、処理中の要求を待たずに終わる。**中断されていない、期限付きの別の ctx を渡す。** ワーカーの終了を待ってから pool を閉じる。先に閉じると、終わりかけの処理が接続を失う。引き受けるのは、停止にかかる時間である。

## 7. 巡回と受信も、入口として薄く保つ

- **巡回**：相手が command なら、巡回が時点を一度取り、query で候補を選び、一件ずつ呼ぶ。個別の失敗の扱いと記録も巡回が持つ。相手が手順なら、`Execute` を一度呼び、要約を記録する。
- **受信境界**：メッセージを契約の型へ変換して手順を呼ぶ。受け取りの確定と再処理は[処理契約](../apply-crosscutting-contracts/SKILL.md#4-コミットの成否が不明なら自動でやり直さない)に従い、コミット結果が不明な件で採った扱いを記録する。

## 8. テストは handler を直接呼ばず、公開の入口から通す

**`NewMux` を `httptest.NewServer` に載せ、生成したクライアントで呼ぶ。** handler の関数を直接呼ぶと、interceptor の登録漏れと並びの逆転が見えない。主体は、トークンと差し替えた検証ポートで切り替える。捨てるのは、テストの速さである。業務の組み合わせはドメインのテストに任せる。[観測する結果](references/example.md#テストで観測する結果)と[テストの共通規約](../apply-go-test-convention/SKILL.md)に従い、[検査](../apply-go-test-convention/SKILL.md#機械検査)を通す。

## 止まるとき

公開する操作、入力、結果、分類、保護契約、判断の持ち主が未決なら、影響する入口を保留する。本番の組み立てを呼ぶ部品が足りないか、interceptor の置き換えが要るなら、検証できない保証を添えて返す。報告には、入口が呼ぶ処理、変換と主体の出どころ、方針と組み立ての変更、観測した結果、担う BDD の ID を書く。
