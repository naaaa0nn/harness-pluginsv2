---
name: write-logs
description: Go のログを log/slog で実装する。どの境界で記録するか、運用上の対応に応じたレベル、記録する属性と伏せる値を決める。「ログを出して」「どこでログを出すべきか」「ログレベルを決めて」と言われたときに使う。
---

# write-logs

ログの実装方法を決めるときは、[勧める形の使い方](../../internal/using-recommendations/SKILL.md)に従い、対象の repository の規約で必要な記録を残せるか確かめる。

記録の判断とログレベルは[失敗とログの共通方針](../../internal/failures-and-logs/SKILL.md)に従う。

## 記録する境界とレベル

各層が同じ失敗を出力すると、一件の障害が複数件に見える。記録する事象を決め、状態を変える操作と認証・認可の拒否は各境界の `LogAttrs` に渡す。大量の読み取りの成功はカウンターで集計する。

受付を完了として記録すると、ワーカーで止まった処理を発見できない。受付と完了は、それぞれの結果を確定した境界が一度ずつ記録し、保存した処理 ID を `operation_id` に使う。

回復したか、影響が残ったかを知る箇所で、記録レベルを決める。再試行で解消し、その事実を記録するだけなら `slog.LevelInfo`、個別の復旧が必要なら `slog.LevelError` を `LogAttrs` に渡す。通知条件は別に設定する。エラーが境界まで届いた時点では、失敗は回復していない。`log.FailureDefaults` で結果とレベルの既定を選ぶ。途中の層は logger に依存せず、handler もエラー別の分岐を持たないため、既定が無いと保存値の破損も INFO になる。回復や残った影響を知る箇所は上書きできる。再処理は効果と冪等性から別に判断する。

`log/slog` の JSON handler は標準出力へ向ける。途中の層はエラーを伝え、破損行の除外など個別対応が変わる処理では、失敗を処理した箇所で記録する。

`main` は `run` の結果を記録し、停止要求は INFO と正常終了コードにする。`Supervise` は予期しない終了や panic を記録し、間隔を広げて再起動する。

## logger は注入する

途中の処理が `slog.Default()` を使うと、入口で設定した出力先や属性を引き継げず、同じリクエストのログを追えなくなる。

組み立て時に、記録を所有する実装に logger を注入する。ctx には logger の代わりに、リクエストごとのログ属性を作るための値を渡す。

複数のログに相関 ID を足す `slog.Handler` を使う場合は、`WithAttrs` と `WithGroup` でもラッパーを維持する。外れると `logger.With` で属性を足した後のログから相関 ID が消える。

## 記録を観測するテスト

操作の戻り値が正しくても、ログの欠落や重複は戻り値だけでは分からない。

運用上の記録が要件なら、観測用 handler で回数、レベル、属性を確かめる。それ以外のテストは `slog.New(slog.DiscardHandler)` を使う。

## メッセージと属性

ID や時間をメッセージに埋め込むと、同じ事象でも文が変わって集計しにくい。外部エラーをそのまま渡すと、文中の秘密は属性名による伏せ字を通り抜ける。

メッセージは事象と取った行動を定型文で書く。値は `LogAttrs` に型付きの属性で渡す。キーは snake_case にし、単位をキーと値でそろえる。時刻は UTC で渡し、属性は入れ子にしない。

| キー | Go の型・値 | 値を設定する箇所 |
|---|---|---|
| `actor_type`、`actor_id` | `string`。種別は `user`、`service`、`scheduled_job`、`unauthenticated`。未認証なら ID を省略する | 認証が確認した内部 ID を設定する。受信境界は確認済みの送信元、ワーカーは組み立てで定めたジョブ名を使う |
| `on_behalf_of_id` | `string`。代理された主体の内部 ID | 代理関係を確認する認可処理 |
| `operation`、対象別の ID（`book_id` など） | `string`。操作名には Connect の `req.Spec().Procedure` を使える | 境界が操作名を、入力の変換や対象の解決を行う処理が検証済みの ID を設定する |
| `outcome` | `string`。`accepted`、`success`、`partial_success`、`rejected`、`failed`、`unknown` | 結果が確定した境界。成否が不明なら処理契約による照合の結果を使う |
| `error_category`、`reason`、`sqlstate` | `string`。分類、承認済みの固定理由コード、SQLSTATE | 分類と SQLSTATE は `log.ErrorAttrs`、理由は拒否・失敗の根拠を知る箇所。RPC で個別の理由が無い場合は公開 Code を使う |
| `request_id`、`operation_id` | `string`。呼び出し単位の ID と、受付以降をたどる処理 ID | 呼び出しの境界、処理の受付を確定する箇所 |
| `failed_step` | `string`。失敗箇所を指す定型値 | 具体エラーの発生箇所 |
| `duration_ms` | `int64` の経過ミリ秒 | 記録する境界 |
| `scope`、`processed_count`、`failed_count` | `string` の処理範囲、`int` の処理件数・失敗件数 | 手順が結果の型で返し、巡回境界が一件で記録する。一部成功の要約は INFO。対象別の失敗は処理した箇所で WARN または ERROR にし、同じ処理 ID を使う |

許可した内部 ID を値オブジェクトから取り出す。氏名など値だけで本人が分かる情報、外部エラーの文言、panic 値は整形しても出力しない。panic は `panic=true` と `runtime.CallersFrames` で得た関数名・ソース位置を記録する。`ReplaceAttr` のキーによる伏せ字は追加の保護に使える。

RPC、受信、巡回の境界でログの属性を組み立てるときは、[ログの実装例](references/log-attributes.md)を読み、値を作る所と渡し方を決める。RPC と JSON 出力のテストは [develop-handler](../develop-handler/SKILL.md) の例に示す。

## 止まるとき

ドメインの結果はエラーかコマンドの結果で伝える。失敗を成功に丸めたい要求や、ログを監査の一次記録にする要求は、必要な結果と記録を決める人へ返す。
