# development-convention

**言語に共通する実装の進め方と責務の置き場を定め、合意済みの振る舞いをコードとテストで守る plugin。**

## どういう時に使うか

どこに判断を置くか、API と保存の形をどうするか、どこから実装を始めるか、既存の不具合をどこで直すかを決めたいときに使う。

- 「複数の記録が関わる更新で、どこが条件を判定し、どこで確定するか決めて」なら `apply-layer-convention`。
- 「この機能の API の形を決めて」「この項目を消すと誰が壊れるか見て」なら `define-api-schema`。
- 「この制約を、今のデータを壊さずに足す移行を書いて」なら `define-db-schema`。
- 「この機能を、API、保存、画面、インフラまで通して作って」なら `playbook`。
- 「合意した API の約束から、受け入れテストを起点にこの場面を実装して」なら `develop-inside-out`。
- 「この公開関数が今の要求に必要か確かめて」「不要な公開面を外して」なら `write-readable-code`。
- 「同じ不具合が別の呼び出し方でも起きる。再現して根本原因を直して」なら `fix-root-cause`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`apply-layer-convention`](skills/apply-layer-convention/SKILL.md) | 対象処理の業務判断、設計、既存コード。ソフトウェアアーキテクチャを決めていれば、どのコンポーネントが、どの仕組みで、どの非機能要件と業務制約を満たすかと、検知と復旧の手順 | 実装パターン、責務と依存方向、同時に確定する範囲と失敗を閉じ込める方針。非機能要件と業務制約を満たす仕組みの持ち主と、非機能要件で落とした置き方 |
| [`define-api-schema`](skills/define-api-schema/SKILL.md) | ユースケース、業務知識、永続化の資料、あれば画面のワイヤーフレームと動線、今のスキーマと呼び手 | API の約束。スキーマの差分、場面ごとの操作と結果の種類、壊す変更と影響を受ける呼び手 |
| [`define-db-schema`](skills/define-db-schema/SKILL.md) | 永続化の資料、あれば技術設計が選んだ仕組み、今のスキーマと既存の行、動いているコード | スキーマと移行の差分、業務制約ごとの表し方、合わない行の行き先、適用の順と戻せない手順 |
| [`develop-inside-out`](skills/develop-inside-out/SKILL.md) | 確定した業務・設計資料（コンポーネントが満たす非機能要件、業務制約とその仕組み、検知と復旧の手順を含む）、対象場面、API の約束 | 先に失敗を確認した受け入れテスト、内側から各層で検証した実装、未確認の目標値 |
| [`fix-root-cause`](skills/fix-root-cause/SKILL.md) | 症状の報告、期待結果の根拠、実装と呼び出し経路 | 再現テスト、原因を共有する一か所の修正と検証結果 |
| [`playbook`](skills/playbook/SKILL.md) | 確定した資料一式、対象の repository | 一周の進行。段ごとの証拠、スキーマ・移行・コードの差分、戻した食い違い、止まっている段 |
| [`write-readable-code`](skills/write-readable-code/SKILL.md) | 対象コード、業務の語と根拠、テストの目的、公開シンボルと現在の契約 | 業務の言葉で名前・コメントを整えたコード。テストの都合で実装の責務を変えずに扱う。公開面ごとの必要・不要・未決と根拠 |

内側から実装するときは、一つの利用場面と API の約束から受け入れテストを書き、意図した理由で失敗することを観測する。そのうえで、下の層が通ってから次の層へ進む。

## 対象範囲

表の「受け取るもの」は、資料になっていなくてもよい。依頼、コード、利用者の答えから分かれば進め、分からない結果に関わる部分だけを保留する。

業務規則、保存の保証、コンポーネントが満たす非機能要件は、ここでは決めない。決まっていない答えと、実装して見つけた食い違いは持ち主へ渡し、資料は書き換えない。業務の決まりなら `business-core` plugin の `examine-feedback`、利用者の達成や画面なら `user-experience` plugin、構成で満たせない保証なら `technical-design` plugin の `playbook` が受け取る。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定する。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入する。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin development-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加する。
