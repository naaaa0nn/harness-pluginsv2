# development-core（開発コア）

**合意した仕様を実装し、本番で仕様どおりに動かし続け、要求が変わっても正しく変え続けるための plugin である。** 言語は問わない。進め方の理由は[コンセプト](コンセプト.md)にある。

型、テスト、DB の制約で業務ルールへの違反を防ぐ。不具合が起きたら、検知から影響の停止、修正のデプロイ、データの訂正までを速やかに行う。

何を作るか、何が正しいか、どんな構成にし、どの目標値を満たすかは、ここでは決めない。

## 三つの戦略

| 戦略 | 選ぶとき | 判断の範囲 |
|---|---|---|
| [実装の戦略](skills/implementation-strategy/SKILL.md) | どの入口からも業務ルールが守られるように設計する | 判定に使う値、集約、トランザクション、クエリの範囲と、再送や失敗時に返す結果を決める |
| [検証の戦略](skills/verification-strategy/SKILL.md) | 違反を早く見つけ、起きた影響から復旧できるようにする | 仕様を確認し、各層で何を検査するかを決める。切り替えと切り戻しの試験、本番での検知、復旧と再発防止も扱う |
| [変え続ける戦略](skills/change-strategy/SKILL.md) | 既存のコード、データ、利用者を抱えたまま、新しい実装へ切り替える | 変更の要否と完成形、既存の利用者やデータへの影響を確かめる。作り直す場合は、新旧を同じ検査で判定し、移行と切り戻しまで含めて継ぎ足す案と比べる。切り替え順、戻せる範囲、互換処理を外す条件を決める |

## テーマの詳細

- [整合性の設計](skills/implementation-strategy/references/consistency/ensure-consistency.md)は、集約をまたぐ決まりについて、前提を変える操作をどこで競合させ、どの変更を一緒に確定するかを決める。
- [テスト設計](skills/verification-strategy/references/tests/design-test-cases.md)は、変更による違反を再現する層、手法、観測結果、見逃す範囲を返す。
- [コードの整理](skills/change-strategy/references/simplification/reduce-code.md)は、対象のコードや差分から不要な処理を見つけ、合意した振る舞いを保てる形を示す。

## 実装の原則

- [合意済みの仕様に従い、発生済みの事実を記録する](internal/implementation-principles/SKILL.md#1-合意済みの仕様に従い発生済みの事実を記録する)。未決の仕様を補うと、利用者に合意していない結果を返す。
- [業務上の判定を一元化し、結果の整合性を保つ](internal/implementation-principles/SKILL.md#2-業務上の判定を一元化し結果の整合性を保つ)。同じ判定を別々に持つと、一方だけを直したときに可否が食い違う。
- [違反を検出できる最も早い段階で止める](internal/implementation-principles/SKILL.md#3-違反を検出できる最も早い段階で止める)。早く分かる違反を後回しにすると、その値で処理が進み訂正が必要になる。
- [違反を検出できることを検証する](internal/implementation-principles/SKILL.md#4-違反を検出できることを検証する)。狙った違反で検査が失敗するかを確かめなければ、違反があっても合格する検査が残る。

## 推奨する設計と検証方法

- 業務モデルに判定を置く [ドメイン駆動設計](skills/implementation-strategy/references/model/domain-driven-design.md) と、表示が独立に変わる場合の [CQRS](skills/implementation-strategy/references/model/cqrs.md) を勧める。入口ごとに判定を置くと結果が食い違うことがあり、表示と判定で型を共有すると表示項目の追加が判定にも影響するためである。
- [純粋関数](skills/implementation-strategy/SKILL.md#業務の判定と副作用を分ける)で判定と副作用を分け、[インサイドアウト TDD](skills/implementation-strategy/references/build/inside-out-tdd.md)で判定から実装する。判定が読み取りや書き込みに埋もれると、正しさを確かめるだけでも DB や画面の準備が要る。
- [古典派のテスト](skills/verification-strategy/references/tests/design-test-cases.md#テストダブルとテストデータで再現条件を作る)で、公開操作の結果と実行後の状態を調べる。呼び出しだけを検査すると、SQL や制約の誤りで保存結果が変わっても見逃す。
- 検証戦略が未決なら[標準の検証戦略](skills/verification-strategy/references/strategy/recommended-strategy.md)から始める。仕様、実装、リリース、本番で別々の違反を検出し、復旧まで確かめる。機能テストだけでは、リリース後の負荷や切り戻しで起きる問題を見逃す。

## 言語別の plugin との役割分担

**開発コアは言語に依存しない原則を示す。言語別の plugin は、その言語で使うツールや型を含めて、具体的な実装方法を提案する。** どちらが担当するかは、別の言語でも同じ指針が成り立つかで決める。

| 項目 | 開発コアの指針 | 言語別の実装方法（Go の例） |
|---|---|---|
| [失敗](internal/failures-and-logs/SKILL.md) | 受け取った人が取れる対応に応じて分類する | 分類を表す型、DB のエラーと分類の対応表 |
| [ログ](internal/failures-and-logs/SKILL.md) | 一件を調べると誰の対応が変わるかで、記録する出来事を選ぶ。運用担当者に求める対応でレベルを決める | `log/slog` で記録する箇所と属性 |
| [テスト](skills/verification-strategy/references/tests/design-test-cases.md#テストダブルとテストデータで再現条件を作る) | 本番と同じ製品の DB を使い、実行結果と実行後の状態を検証する | dockertest での起動方法、テスト関数の実装方法 |
| [検証戦略](skills/verification-strategy/references/strategy/recommended-strategy.md) | 何をどの検証で確かめ、いつ実行するか | 使うツール、コマンド、CI の job の分け方 |
| [lint](skills/verification-strategy/references/static-analysis/configure-static-checks.md) | 機械的に判定できる違反を選ぶ基準 | lint の設定と同梱する検査 |

## 仕事ごとの入出力

[三つの戦略](#三つの戦略)から入口を選ぶ。機能の実装、修正、スキーマ、検証を単独で頼む場合に渡すものと返るものを示す。

| 仕事 | 頼む言葉 | 受け取るもの | 返すもの |
|---|---|---|---|
| [機能の実装](skills/implementation-strategy/references/build/implement-feature.md) | 「この機能を作って」「設計だけ見せて」「この決まりをどこに書くか決めて」 | 業務ルールとシナリオ、対象の repository。あれば、非機能要件と業務制約を満たす仕組み、検知と復旧の手順 | 業務ルールごとに、実装する箇所と、違反を検出するテストを示す表。スキーマ、マイグレーション、コード、画面、インフラの差分と工程ごとの証拠。設計だけの場合は表を返す |
| [API スキーマの設計](skills/implementation-strategy/references/schema/api-schema.md) | 「API の形を決めて」「この項目を消すと動かなくなるクライアントを調べて」 | クライアントの目的、受け付ける条件と拒否理由、現行のスキーマとクライアント | API 仕様。スキーマの差分、操作と結果の種類、レスポンスに含める文面、破壊的変更と影響を受けるクライアント |
| [DB スキーマと移行の設計](skills/implementation-strategy/references/schema/database-schema.md) | 「テーブルを作って」「この制約を足す移行を書いて」 | 保存する事実、業務制約、決定済みの仕組みがあればその内容、現行スキーマと既存レコード、稼働中のコード | スキーマとマイグレーションの差分、新しいスキーマに適合しないレコードの処理先、適用順序と取り消せない手順 |
| [不具合の原因の分類と修正](skills/verification-strategy/references/recovery/correct-defects.md) | 「このバグを直して」「本番でこうなった」 | 症状、期待する結果の根拠、コード | 原因の分類（実装の誤り、仕様未確定、発生済みの事実）。再現テスト、一か所の修正、誤ったレコードの件数 |
| [実装の受入検証](skills/verification-strategy/references/acceptance/assess-readiness.md) | 「引き渡してよいか」「テストは通ったが、検証は十分か」 | 対象のコミット、合意した要件、テストと実行の記録 | 合意済みの仕様から得た期待値と実装の結果が食い違う具体例。要件の条件ごとに、違反を再現するケースと検出結果。受け入れ可否と修正箇所 |
| [業務ルールとコードの照合](skills/verification-strategy/references/acceptance/compare-rules-and-code.md) | 「業務の決まりとコードが合っているか見て」「決まりを変えたので、ずれていないか確かめて」 | 業務ルール、外部から呼び出せる操作、対象のコミット | 業務ルールから得た期待値と実装の結果が食い違う具体例と、誤りの所在。仕様の根拠がない判定 |
| [静的検査の設計](skills/verification-strategy/references/static-analysis/configure-static-checks.md) | 「lint を整えて」「この間違いを機械で止めて」「分岐の漏れを検査して」 | 防ぎたい誤りや適用する規約、対象コード、現行の lint 設定 | 型、lint 設定、独自の検査、違反例と適合例のテスト。検査対象にしなかった違反と理由 |

## 対象範囲

入力は文書である必要はない。依頼、コード、利用者の回答から確認できる内容で進め、期待する結果を特定できない部分だけを保留する。

業務ルール、永続化の保証、コンポーネントの非機能要件は、それぞれの担当者が決める。仕様の未決事項と実装時に見つかった不整合は、その仕様を決める人に報告する。仕様資料の修正も担当者に委ねる。

## ほかの plugin と組み合わせる

この plugin は単独でも使える。組み合わせる場合は、表に沿って成果を受け渡す。

| 組み合わせる plugin | 受け取るもの、渡すもの | 組み合わせる利点 | 単独で使う場合 |
|---|---|---|---|
| `business-core` | 受け取るものは業務知識と永続化の仕様。渡すものは、仕様未確定の具体例、業務ルールと食い違う具体例と根拠、実態と食い違う既存レコード | 実装とは独立に期待値を決められる | 依頼、合意に基づく既存のテスト、利用者の回答から期待値を集める |
| `user-experience` | 受け取るものはユースケース、ワイヤーフレーム、動線。渡すものは、目的達成の条件や画面表示の内容が未確定の具体例 | 利用者が次に操作するために必要な情報を API が返せる | 依頼と利用者の回答からシナリオを集める |
| `technical-design` | 受け取るものは、各コンポーネントが満たす要件とその仕組み、検知・復旧の手順と検証方法、形式検証で違反が見つかった操作順序。渡すものは、要求された保証を満たせない具体例 | 停止や再送時にも業務ルールが満たされるよう、実装箇所を決められる | 現行の構成と制約を、コードと利用者の回答から確認する |
| `security-design` | 受け取るものは、入口の保護対策、成立する攻撃経路、対策の優先順位 | 利用できる主体と範囲を、入口ごとに漏れなく実装できる | 入口ごとに、呼び出しを許可する主体、対象、上限、拒否条件を書く |
| `explore-essence` | 渡すものは、増え続ける分岐と、困っている具体例。受け取るものは、それらを一つの理由で説明できる捉え方 | 分岐が増える原因から見直せる | 分岐ごとに、無くせるかを確かめる |
| `go-convention` | 渡すものは業務ルールの実装箇所、API と DB のスキーマ、実装対象のシナリオ。受け取るものは実装とテスト | Go の型、ライブラリ、テストの推奨を実装に適用できる | 対象の repository の書き方に合わせる |
| `react-convention` | 渡すものは API スキーマと実装対象のシナリオ。受け取るものは実装とテスト | サーバーと画面を同じ API 仕様に基づいて実装できる | 対象の repository の書き方に合わせる |
| `terraform-convention` | 渡すものは、その機能の実装に必要なインフラ。受け取るものはコードと、適用で削除されるリソース | アプリケーションとインフラの変更を同じ実装作業でそろえられる | 対象の repository の書き方に合わせ、`plan` に意図しない変更と削除が無いことを確かめる |

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin development-core
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
