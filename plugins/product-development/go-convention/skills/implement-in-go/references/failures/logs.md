# 結果を確定した境界で、一度だけログに残す

**Go では、結果を確定した境界に logger を注入し、途中の層は logger を持たず、エラーを返す。** 例外は、操作が続くか成功し、呼び出し元に返すエラーに現れない失敗である。それを処理した次の部品が、logger を受け取って記録する。

- [復元で見つけた記録のおかしい所](../model/restore-from-events.md#おかしい記録も復元を止めずに報告する)は、復元したリポジトリ。
- [一覧から除いた壊れた行](../query/query-service.md#3-欠けていることを隠さない)は、クエリサービス。
- [手順が処理し終えた個別の失敗](../usecase/outbox-delivery.md)は、手順の usecase。
- [競合によるリトライと、後始末の失敗](../crosscutting/transaction-manager.md#5-ロールバックした試行の副作用を残さない)は、トランザクションマネージャー。

対象の repository にログの規約があれば、それを優先する（[推奨の適用基準](../../../../internal/using-recommendations/SKILL.md)）。何を、どのレベルで記録するかは[ログの記録](../../../../internal/operation-logs/SKILL.md)が持つ。実装には `log/slog` を使う。

## 1. 結果を知る者だけが記録する

Go で記録する境界、非同期処理の受付と完了、保護された情報の読み取りは、[ログの記録箇所と相関 ID の規約](../../../../internal/operation-logs/SKILL.md#1-結果が分かった所で一度だけ出す)に従う。捨てるのは、途中の経過をログで追えることである。

**ログレベルは `failure.Of(err).Level(situation)` が[対応表](errors.md#4-応答とログは一つの判定から作る)の既定から決める。** 記録する側は、[処理の結末の規約](../../../../internal/operation-logs/SKILL.md#4-レベルは受け取った人にしてほしいことで決める)に従って `failure.Answered`、`failure.NextRun`、`failure.GaveUp`、`failure.Settled` のいずれかを渡す。再処理するかは、レベルから決めない。

常駐処理を監視する関数 `Supervise` は、予期しない終了と panic を記録する。`Supervise` の置き場、再起動、停止要求の記録は[プロセスの起動と停止](../entry/process-lifecycle.md)に従う。

## 2. 記録の欠けは、型とテストで気づけるようにする

**記録する部品に logger を注入する。** `slog.Default()` では、入口で決めた出力先と属性が効かないまま動く。ctx に logger を入れる方式でも、入れ忘れを型で検出できない。ctx には、境界が作った `log.Operation` だけを載せ、内側の処理が確認済みの主体と対象の ID を書き足す。引き受けるのは、コンストラクタの引数が増えることである。JSON handler を標準出力へ向ける。

`slog.Handler` を包んで相関 ID を足すなら、`WithAttrs` と `WithGroup` も、包んだ handler を返す。埋め込みに任せると内側の handler が返り、`logger.With` を使った後のログから相関 ID が消える。

テストでは、記録が要件なら観測用の handler で件数、レベル、属性を確かめる。戻り値だけでは記録の欠落や重複を検出できない。要件でなければ `slog.New(slog.DiscardHandler)` を渡す。RPC のログのテストは [操作ログのテスト](../../assets/examples/api/internal/handler/lending/operation_logger_test.go)にある。

## 3. 外部の文言を信じず、`err.Error()` を渡さない

**外部エラーの文言は記録せず、定めた属性で失敗を記録する。** 外部の文言には入力値や接続情報が混ざる。`failure.Failure` の `Attrs` が、種類、理由コード、成否不明か、SQLSTATE、失敗箇所を共通の名前で返す。属性名で伏せる `ReplaceAttr` では、文の中の秘密を消せないので、追加の保護として使う。panic の値も出さず、`panic=true` と、`runtime.CallersFrames` で得た関数名と位置を出す。捨てるのは、外部の文言をログで直接読めることである。

**ログメッセージは定型にし、値は属性で集計できるようにする。** 値は `LogAttrs` に、入れ子にしない snake_case の属性で渡す。`logger.Info("...", "key", v)` は、キーと値の対が崩れてもコンパイルが通り、`!BADKEY` として出る。値を文に埋めると、同じ事象を集計できない。単位はキーに書き（`duration_ms`）、時刻は UTC にする。使うキーと、値を入れる箇所は[属性の表](log-attributes.md#属性)に従う。

## 止まるとき

失敗を成功として記録したい要求や、ログを監査の唯一の記録にする要求があれば、実装者は、必要な処理結果と記録を決める人にその要求を差し戻す。
