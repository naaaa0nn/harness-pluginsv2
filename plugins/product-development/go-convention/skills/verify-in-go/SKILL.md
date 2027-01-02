---
name: verify-in-go
description: 業務の決まりどおりに動くかを、Go で検証する。Go の「テストを書いて」「何をどこでテストする？」「何を mock にしてよいか」「テストデータの作り方を決めて」「BDD の網羅を確かめて」「Go で PBT を書いて」「Go でファジングして」「競合のテストを書いて」「モデルのトレースを Go で確かめて」「このテストが揺れる」「このテストは誤りを見つけられるか」と言われたとき、また Go の実装や変更の途中でテストが要るときに使う。形式モデルが書き出した期待結果との比較、ステートフル PBT、実物の DB と同時実行のテスト、壊して赤を見る確認と、共通のテストの形（対象一つにテスト関数一つ、テーブル駆動、id / name / description と資料の BDD の転記、差し替えてよい境界、決定的な Builder と持ち主の書き込み経路、dockertest）で書く・直す。
---

# 実装した理解が正しいかを Go で検証する

**自分が実装した部品は実物を使い、誤りを入れるとテストが落ちることまで確かめる。差し替えは時計、ID、外部の境界に限る。** 内部の部品を差し替えると、本番で接続できなくてもテストが通る。

対象の repository にテストの規約があれば、それを優先する（[推奨の適用基準](../../internal/using-recommendations/SKILL.md)）。表とループの形は、どの層でも[完全な例](assets/examples/domain-test.md)にそろえる。

## 検証の輪：失敗をモデルで再生し、決まりと守りを直す

**見つけた失敗は、コードを直す前に形式モデルで再生する。** 決まりに穴があれば、決め直してからモデルとコードを直す。誤った決まりを残すと、モデルは誤った期待結果を出し続け、直したコードもその期待結果で判定される。

```mermaid
---
title: 検証の輪を Go で回す
config:
  themeVariables:
    fontSize: 16px
    lineColor: "#8ab6ec"
  flowchart:
    nodeSpacing: 24
    rankSpacing: 52
    wrappingWidth: 240
---
flowchart TB
    verify["決まりを形式検証<br/>（Alloy・Quint）"]
    compare["書き出した期待結果と<br/>Go の実行結果を比較<br/>（go test）"]
    search["モデルの範囲外を探索<br/>（rapid の PBT）"]
    replay["縮めた操作列を<br/>形式モデルで再生"]
    fix["決まりに反する<br/>コードかモデルを修正"]
    rules["決める人が<br/>決まりを見直す"]
    scope["モデルを広げて再生するか<br/>PBT・実物の DB で検証"]
    verify -->|"トレース"| compare -->|"期待どおり"| search
    compare -. "食い違い" .-> replay
    search -. "失敗" .-> replay
    replay -->|"モデルが許さない結果"| fix
    replay -->|"モデルは許すが、<br/>業務で困る"| rules
    replay -->|"モデルで表せない"| scope
    classDef normal fill:#162436,stroke:#8ab6ec,color:#f2f2f2,stroke-width:2px
    classDef failed fill:#2e1216,stroke:#ff1f2a,color:#f2f2f2,stroke-width:2px,stroke-dasharray:5 3
    class verify,compare,search,fix,rules,scope normal
    class replay failed
    linkStyle 2,3 stroke:#ff1f2a
```

決まりかモデルを直したら形式検証に戻り、コードを直したら違反が最初に入った層から検証し直す。

- **操作の順、同時の操作、関係の組み合わせで結果が変わる決まりは、実装前に形式検証する。** テストは決まりに忠実なコードを通すので、決まり自体の穴を見つけられない。形式検証は Go の検証作業の範囲外で、Go のテストでは形式モデルが書き出したトレースを使う。
- **形式モデルがある決まりは、モデルが書き出した期待結果と比べる。** 判定を Go のテストにも書くと、決まりを変えたときに食い違う。引き受けるのは、トレースを再生成し、全件を実行する手間である。書き方は[モデルベーステスト](references/model-based-testing.md)に従う。
- **同時に動く操作では、逆向きにも調べる。** 競合のテストで実際に起きた操作と結果を記録し、[モデルがその記録を説明できるか](references/model-based-testing.md#同時に動かした実行の記録をモデルに照らす)を確かめる。モデルが書き出さなかった順序のずれが見つかる。
- **モデルの範囲外の振る舞いは PBT で探す。** 先の操作で結果が変わるなら、操作の列を生成する[ステートフル PBT](references/stateful-pbt.md)を使う。値の組み合わせだけで破れる性質なら、`rapid.Check` の中で値を生成し、操作を一度だけ呼んで確かめる。形式モデルがない決まりで操作列の結果を比べるときは、テストに実装と独立した小さなモデルを置く。
- **失敗したら、縮めた操作列を JSON などに書き出し、モデルで再生する。** 操作列をモデルで再生した結果に応じて何を直すかは、[反例が見つかったとき](references/handle-counterexamples.md)で決める。

モデルと Go の結果の一致が示すのは、検査した範囲と、実行したトレースの範囲に限られる。

## 検証の順序と次へ進む条件

同じ範囲の証拠があれば使い、最初に条件を満たしていない工程から進む。どこで何を確かめるかは[ディレクトリごとのテスト](references/where-to-test.md)、どのコマンドで走らせるかは[検証の構成](references/verification-commands.md)にある。

| いつ | Go で何をする | 次へ進む条件 | 開く資料 |
|---|---|---|---|
| 実装前 | 資料の BDD と決まりから期待結果を取り、担う層を決める | 変える結果と保つ結果に、根拠、成立と拒否の場面、観測する結果がある | [ケース表](references/case-table.md)、[完全な例](assets/examples/domain-test.md) |
| 期待結果の確定後 | 形式検証の要る決まりのトレースを受け取り、`testdata/` に置く | 決まりとモデルの対応、検査範囲、結果を示せる。対象外や省略には根拠がある | [モデルベーステスト](references/model-based-testing.md) |
| 実装中 | 変えた package に `go vet` と `go test -race -shuffle=on` をかける。新しい実装では、決まりを強制する処理を書く前に赤を見る | 狙った違反で赤になり、実装後に同じテストが通る | [完全な例](assets/examples/domain-test.md)、[いつ、何を実行するか](references/verification-commands.md#いつ何を実行するか) |
| コードがそろったら | トレースをドメインの公開操作で実行し、保存と復元が関わるならリポジトリでも実行する | トレースがあれば全件を比べた。対象外は、決まりから導いた例で確かめた | [モデルベーステスト](references/model-based-testing.md) |
| 比較後 | 例で尽くせないか、形式モデルの範囲外にも結果が変わる値や操作の列があれば、rapid でそれを生成する | 受理と拒否の件数か、例で覆う境界を示せる。形式モデルの範囲外を調べたなら、そこに届いた件数も示せる。失敗をシードで再現できる | [ステートフル PBT](references/stateful-pbt.md) |
| PBT か例の確認後 | 本番と同じ製品の DB で、SQL、制約、同時実行を試す | 守りを外して違反を見て、戻して保存された行を確かめた。形式モデルがあれば、競合の実行記録をモデルが説明できた。競合が対象外なら根拠がある | [テスト用の DB](references/database-tests.md)、[同時実行テスト](references/concurrency-tests.md) |
| DB の確認後 | 本番と同じ組み立てのサーバーを `httptest` で起動し、応答、認可、エラーの変換を確かめる。利用者の目的は、配布する構成の E2E で試す | 目的を果たせることか、省いた根拠を示せる | [検証の構成](references/verification-commands.md) |
| 受入前 | 赤の記録が足りない守りに、欠陥を一つ入れる | 守りごとに赤と緑を示せる。赤にならなければ、理由と対応か未確認の範囲が分かる | [ミューテーションテストの結果の確認](references/mutation-results.md#ミューテーションテストの結果の確認)、[同時実行の赤](references/concurrency-tests.md#赤を確かめる) |
| 検出力の確認後 | CI の変更も頼まれていれば、同じコマンドを CI に置き、PBT の試行を増やす検査と `govulncheck` を定期に走らせる。頼まれていなければ、CI は変えず、足す検査の候補と根拠を返す | 日々の検査の範囲、頻度、担当、期限が決まった | [いつ、何を実行するか](references/verification-commands.md#いつ何を実行するか) |

形式検証が必要な決まりで形式検証を省けるのは、業務の決まりを決める人が、実装前に決まりの穴を見つける機会を失うと承知した場合に限る。手間は理由にならない。単純な計算や一つの境界で結果が決まる決まりは、具体例と必要な PBT で確かめる。

## どのディレクトリで、何をテストするか

**一つの誤りは、それを直接観測できる最も内側のディレクトリでテストし、外側では、組み合わせた時に初めて起きる誤りだけを確かめる。** 同じ組み合わせを全部の層で試すと、決まりを一つ変えるたびに全部のテストを直すことになる。迷う時は[テストする層を選ぶ](references/where-to-test.md#置き場を決める)。

| 対象 | テストの書き方 |
|---|---|
| 集約・値オブジェクト | [可否、状態、イベント](references/test-domain.md) |
| リポジトリ | [保存した行と復元](references/test-repository.md) |
| usecase・Outbox | [手順とコミットの範囲](references/test-usecase.md) |
| query・usecase/query | [取得結果と読み取り時点](references/test-query.md) |
| RPC・受信・巡回 | [入口の保護と応答](references/test-handler.md) |
| 外部サービスの呼び出し | [変換と失敗の扱い](references/test-external.md) |
| 競合 | [同時実行の再現と観測](references/concurrency-tests.md) |
| トランザクション管理 | [分離レベル、リトライ、終了](references/test-transaction-manager.md) |

## 頼まれ方から探す

| 頼まれたこと | 先に読む箇所 |
|---|---|
| 「テストを書いて」 | 先に[層を選ぶ](references/where-to-test.md#置き場を決める)。[六つの規約](references/test-principles.md)と[完全な例](assets/examples/domain-test.md)に、選んだ層の資料を足す |
| 「何をどこでテストする？」「このテストはどのディレクトリに置く？」 | [ディレクトリごとのテスト](references/where-to-test.md) |
| 「BDD の網羅を確かめて」 | [照合コマンド](references/case-table.md#照合コマンド)、[規約 4](references/test-principles.md#4-期待はコードの外から取る) |
| 「何を mock にしてよいか」「テストデータの作り方を決めて」 | [規約 2](references/test-principles.md#2-自分が作ったものは本物で試す) |
| 「モデルのトレースを Go で確かめて」「競合の実行がモデルどおりか調べて」 | [モデルベーステスト](references/model-based-testing.md) |
| 「Go で PBT を書いて」 | 先の操作で結果が変わるなら[ステートフル PBT](references/stateful-pbt.md)。値の組み合わせだけで破れる性質なら、[検証の輪](#検証の輪失敗をモデルで再生し決まりと守りを直す)にある、`rapid.Check` の中で操作を一度だけ呼ぶ形 |
| 「Go でファジングして」「壊れた入力で落ちないか試して」 | [Go の標準のファジング](references/fuzzing.md) |
| 「すでにある保存処理の結果とロールバックを確かめて」 | SQL と制約は `repository`、コミットの範囲は [`usecase` のテスト](references/test-usecase.md)で確かめる。[検証の構成](references/verification-commands.md)、[テスト用の DB](references/database-tests.md)、[記録を観測する層と比べ方](references/test-repository.md) |
| 「競合のテストを書いて」 | [規約 5](references/test-principles.md#5-同時実行はトランザクションを張る所で順序を決めて確かめる)、[同時実行テスト](references/concurrency-tests.md) |
| 「このテストが揺れる」 | 競合なら[割り込みの順を決める部品](references/concurrency-tests.md#割り込みの順を決める部品)、DB を使わない待機や goroutine なら、仮の時計で進める `testing/synctest`。DB の行や起動の待ちなら[DB の分け方](references/database-tests.md#同時に走るテストごとにdb-を分ける)、PBT ならシードでの再現（[手順](references/stateful-pbt.md#公開コマンドの列を生成し操作ごとに結果と状態を確かめる)）。再実行で合格にしない |
| 「このテストは誤りを見つけられるか」 | [規約 1](references/test-principles.md#1-落ちるのを見るまでテストを信じない)、[ミューテーションテストの結果の確認](references/mutation-results.md#ミューテーションテストの結果の確認) |
| 探索的テストや本番で見つかった一件を直す | 観測を操作の列に直し、[反例が見つかったとき](references/handle-counterexamples.md)から始める |

## どのテストでも守ること

書く前に[六つの規約](references/test-principles.md)を読む。

- **[1. 落ちるのを見るまで、テストを信じない](references/test-principles.md#1-落ちるのを見るまでテストを信じない)** 期待との食い違いで落ちるのを見てから実装し、誤ると損害の大きい行は、書いた後にも壊す。
- **[2. 自分が作ったものは、本物で試す](references/test-principles.md#2-自分が作ったものは本物で試す)** 自分の DB とリポジトリは mock にしない。差し替えは、時計、ID、外部の境界に限る。前提は本番の書き込み経路で作る。
- **[3. 公開 API の振る舞いをテストする](references/test-principles.md#3-公開-api-の振る舞いをテストする)** 公開 API だけを通し、対象の関数ごとに一つの表で検証する。
- **[4. 期待は、コードの外から取る](references/test-principles.md#4-期待はコードの外から取る)** 資料、依頼、API の仕様から取り、現行コードの出力を期待結果にしない。
- **[5. 同時実行は、トランザクションを張る所で、順序を決めて確かめる](references/test-principles.md#5-同時実行はトランザクションを張る所で順序を決めて確かめる)** 業務の決まりの競合はユースケースで、業務によらない性質はトランザクション管理で試す。SQL を送る直前で操作を止め、次に進める操作をテストが決める。`time.Sleep` で順序を作らない。

## 機械検査

手元と CI で同じコマンドを使う。lint、`closedtypes`、`layers`、race、生成物の差分、脆弱性、PBT、変異テストを、いつ、どのコマンドで走らせるかは[検証の構成](references/verification-commands.md)に従う。層の実装では、`go build ./...` と対象 package のテストも通す。ケースの識別と BDD の対応は、[照合コマンド](references/case-table.md#照合コマンド)で検査する。BDD をどのテストが担うか、期待結果が正しいか、差し替えが妥当かはレビューで確認する。

## 止まるとき

次のいずれかなら、テストの実装を保留し、不足を依頼者に伝える。

- 公開 API から結果を観測できない。
- 内部を差し替えないとテストを書けない。
- 前提を作れず、直接投入を許す例外にも当たらない。
- 使えるツールでは結果を観測できない。

判断に迷うのがケースの名前と並びだけなら、資料に最も近い形を選んで進む。

## 返すもの

**決まりごとに、次の四つの結論のどれかを、根拠のテスト名、コミット、調べた範囲と一緒に返す。** 合格として扱うのは「成り立つ」だけである。

| 結論 | 当てはまる場合 | 次にすること |
|---|---|---|
| 成り立つ | 欠陥を入れると落ちると確かめたテストが通り、違反の証拠が無い | 調べた範囲を添えて渡す |
| 違反がある | テストの失敗、反例、本番の記録のどれかが決まりに反し、同じ条件で通った証拠が無い。別の条件のテストが通っていても、ここに入る | 決まり、モデル、コードのどれを直すかを決める |
| 証拠が食い違う | 同じコミットの同じ条件で、通った証拠と違反の証拠の両方がある。たとえば、欠陥を入れると落ちると確かめたテストが、`-count=100` で一回だけ落ちた | どちらの証拠が誤っているか、実行のどこが違うかを調べる。再実行で通っても合格にしない。決まりに反する結果が特定の順序で出ると分かったら「違反がある」とする。どちらの結果も決まりが許すなら、テストを直す |
| 未確認 | どちらの証拠も無い。テストは通ったが、欠陥を入れて落ちることを確かめていない場合を含む | テストを用意して走らせるか、欠陥を入れて落ちるかを見る |

- **`go test` の `ok` を、そのまま「成り立つ」と読まない。** `-run` に当たるテストが無くても、`t.Skip` で飛ばしても `ok` になる。`-v` か `-json` の出力で、対象のケースが走って通ったことを確かめる。
- **直したら、直したコミットで走らせた結果だけで結論を選び直す。** 直す前の違反は、回帰テストと記録に残す。
