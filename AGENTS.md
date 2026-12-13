> 共通の規約は /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/AGENTS.md にある。ここには、この repository だけの規則を置く。

# AGENTS.md

このリポジトリは、合意した守る性質とそれが破られる具体例から検証戦略を設計し、変更ごとに検証証拠を評価する marketplace である。

- marketplace が公開するインストール対象は `verification-strategy` package 1件とする。
- package manifest は `design-verification-strategy`、`design-change-verification`、`design-api-test-scenarios`、`design-e2e-test-scenarios`、`plan-exploratory-testing`、`design-invariant-placement`、`verify-change` の7入口を公開する。
- `design-verification-strategy` は、検証対象・検証範囲・検証手法を決め、テスト戦略を含む1本の検証戦略を作る。`design-change-verification` は、機能追加・仕様変更・不具合修正の設計中に、個別変更の検証方針を決めて1本の資料に保存する。`verify-change` は実際の証拠から、検査の有効性、抜け、変更の判断を返す。全体戦略・個別方針・変更評価は Markdown レポートとして、依頼の指定先、または対象リポジトリ規約の保存先に保存し、保存先と結論を返す。保存先を特定できなければ、本文と保存先が未決であることを返す。
- 境界・E2E シナリオ、探索計画、不変条件の持ち場の4入口が共有する、保証したい性質に既存の検証証拠、残余リスク、欠陥を再現できる最小の担当レベルを対応付ける判断は、内部 skill `map-test-coverage` が所有する。保存の仕方と止まる基準は各入口が持つ。
- `design-api-test-scenarios`の資料は、業務ごとの公開契約（公開する操作、入力と出力の業務の意味、呼び手が出会う結果の種類、送り直してよいか）を持ち、受け入れテストと入口の実装の写し元になる。呼び手の識別と権限、結果の種類から Code への写しは横断的関心事の設計を指す。この資料の型（api-test-scenarios）のテンプレートと見本は、`design-api-test-scenarios` の `assets/templates/` と `assets/examples/` が持つ。検査が読む目印も、このテンプレートが定める。
- `design-invariant-placement`の資料は、番号の付いた不変条件ごとに、持ち場の種類（型、版の照合と処理済みキー、状態遷移の条件、DB の宣言の制約、usecase の一つのトランザクション、Outbox の後続の手順と見張り）と持ち場の名前を一つに決めた表を持ち、実装の入力になる。不変条件の番号を振ること、モデルを書いて確かめること、持ち場を実装することは所有しない。表の型と検査が読む目印は、`design-invariant-placement` の `assets/templates/` が持つ。
- 設計の6入口はそれぞれ資料を1本作る。ツール選定、検証の仕組みの構築、探索の実行、バグ修正、性能・セキュリティの詳細戦略は対象外とする。探索的テスト計画は、発見を再現可能な手順、自動チェック、TDDによる修正へ渡す条件までを所有する。
- 古典派を既定とし、対象リポジトリが制御できる協働先は実物を使う。テストで差し替えてよい境界（制御できない外部の境界、時計、ID の発行）の言語に依らない原則は、このpackageの`design-verification-strategy`の`references/test-strategy-judgment.md`が一か所で持つ。差し替えの仕組み（gomock、MSWなど）は実装言語のテスト規約が持つ。BDD IDの文法とテストへの転記も、それぞれの持ち主の規約に従い、このpackageでは定めない。
- CIはローカルの完了判定と同じ検査の集合を走らせることを、戦略の判断として所有する。
- テストピラミッドは件数比率ではなく、同じ欠陥をより小さな境界へ移す判断規則として使う。Small・Medium・Largeは時間だけでなく依存範囲で分類する。
- 探索または運用で見つかった欠陥は、発見時の高水準な操作をそのまま固定せず、同じ失敗を再現できる最小の担当レベルへ下げて自動チェックへ渡す。
- 利用者へは問わない。依頼と合意から決まる部分を進める。答えで成果が変わる論点は、根拠、判断を分ける具体例、選択肢、推奨と理由を一組の未決として決定責任者へ返す。設計の入口は資料を自分で書いて保存する。ほかの plugin の名前、skill、template には頼らない。
- 対象リポジトリ固有の値、層名、保存先、テストフレームワーク、時間上限を既定値として埋め込まない。
