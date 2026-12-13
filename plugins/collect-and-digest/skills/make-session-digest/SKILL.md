---
name: make-session-digest
description: collect-sessionsの非公開索引を使い、対象日に活動したClaude Code / CodexセッションごとのIDと短い要約を1本の日次記録へ保存する。「今日のエージェント作業をまとめて」「セッションを日報にして」「session digest」と依頼されたときに使う。
---

# make-session-digest

セッションの原文を複製せず、対象日に活動したセッションごとの不透明IDと短い要約を、1本のMarkdownとして保存する。利用者は、その日にどのセッションで何をしたかを、後の仕事に使い回せる粒度で振り返れる。本文の形とfront matterの仕様は、この入口のテンプレート [`assets/templates/agent-session-digest.md`](assets/templates/agent-session-digest.md) が持ち、判断が分かれる所は見本 [`assets/examples/agent-session-digest.example.md`](assets/examples/agent-session-digest.example.md) が見せる。どちらも写す対象ではない。資料はこの入口が、テンプレートの節構成と目印に従って書く。

## 入力

対象日の索引は、`collect-sessions` の公開の出力である対象日と日次索引の絶対path（`target_date` と `index`）で受け取る。依頼に無ければ `collect-sessions` を呼び、報告された二つを使う。この入口は索引の作り方を前提にしない。保存先directoryの絶対pathを `output_directory` で受け取る。無ければ、どこへ保存するかで成果物の置き場が変わるので、論点（保存先）、選択肢、推奨と理由を未決として返して止まる。対象日の時刻境界には索引を作るときに使ったタイムゾーンを使う。索引と一緒に受け取るか収集設定で確かめる。subagent の分は、利用者が含めると言ったときだけ含める。任意の `references` は、最初に読み、書くときに追加で従う。

## 要約は共有されるものとして書く

原文にあったことは、日次記録へ書いてよい理由にならない。人や顧客ではなく役割と判断を、secret ではなく「認証設定を更新した」のような作業の意味を、pathやrepository名ではなく変更の種類を書く。迷う情報はぼかして残さず省き、省くと要る意味まで失うなら、要約をやめて止まる。伏せ字、先頭の数文字、hash化は匿名化ではない。出さないものの一覧は、この入口のテンプレートが持つ。原文は指紋の確認と要約に使う。原文のパスを含む `artifact.material` は処理間の非公開入力として受け取り、報告や共有資料に転載しない。全文や作業途中の要約も保存しない。

タグには、利用者が設定か依頼で明示した公開可能な別名だけを入れる。原文から顧客名、repository名、案件名を推測して入れない。明示が無ければ空にする。

## 手順

1. **素材をまとめる。** `python3 scripts/material.py --day-index <index> --date <target_date> [--include-subagents]` を実行する。標準出力のJSONの `artifact.material` がセッションごとのrecords、`artifact.input_hash` が素材のhashである。終了code `2` は索引の不備、対象セッションが書きかけ、または原文の欠落や索引との不一致を示すので止まり、`4` は0件なので空の資料を書かずに0件と報告する。
2. **既存の記録と比べる。** `<output_directory>/<target_date>.md` が既にあれば、そのfront matterの `input_hash` と比べる。同じなら何もせず「変更なし」と報告する。違うときは、利用者がその既存fileの更新を明示している場合だけ進む。明示が無ければ、既存fileの上書きには許可が要るので、差分があることを報告して止まる。
3. **資料を書く。** 素材は、`artifact.material` のJSONと、front matterへそのまま置く `artifact.input_hash`、`artifact.session_count`、`artifact.target_date`。この入口の `assets/templates/agent-session-digest.md` の節構成と目印に従い、`assets/examples/agent-session-digest.example.md` で判断の違いを確かめ、入力の `references` があればそれにも従って書く。保存先は `output_directory` と `<target_date>.md`（更新なら既存fileを書き直す）。前後の日の記録は文脈に使い、対象日の成果には索引の作成に使ったタイムゾーンで対象日に起きた事実だけを含める。保存前に手順1を再実行し、指紋が変わったり検証できなくなったりしたら、その素材で作った内容の確定を止める。素材から要約を書けないときは、足りないものを報告する。

## 出力

保存した日次記録の絶対path、セッション数、`input_hash` を報告する。
