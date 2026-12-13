---
schema: 2
kind: agent-session-digest
target_date: <YYYY-MM-DD>
timezone: <IANA timezone。例 Asia/Tokyo>
input_hash: <素材が与える sha256>
generated_at: <保存時刻。ISO 8601>
session_count: <素材が与える root session の件数>
summary_schema: 1
sessions:
  - source: <素材の source>
    source_id: <素材の不透明化済み source_id>
    observed_at: <素材の observed_at>
generator:
  model: <実際に要約した model ID>
  prompt_ref: agent-session-digest
tags:
  projects: []
  repositories: []
  purposes: []
  decisions: []
  open_questions: []
---

# <対象日> エージェントセッションの日次記録

<!-- 外しやすい点
- この資料は共有される。原文にあったことは、書いてよい理由にならない。次のものは出さない。
    誰かを特定できる情報（氏名、メールアドレス、アカウント名、顧客名、組織名）。
    token、credential、secret、cookie、内部URL、非公開の host 名。
    native session ID、絶対path、cwd、branch 名、repository URL、利用者が承認していない repository 名や案件名。
    system prompt、tool の入出力、ログ、コードや会話の原文の長い引用、native compact summary。
    契約、価格、脆弱性、未公開機能のように、公開してよいかを確かめられない内容。
- 出さずに意味を残す。人物や顧客は役割と行った判断で、secret は「認証設定を更新した」のような作業の意味で、repository や path は「対象実装」「設定」「テスト」のような変更の種類で書く。伏せ字、先頭の数文字、hash 化は匿名化ではない。迷う情報はぼかして残さず省き、省くと要る意味まで失うなら、要約をやめる。
- 会話を時系列でなぞらず、発言を言い換えない。後の仕事に使い回せる事実と判断（達成、変更、判断、却下、検証、未解決、次の一手）へ組み直す。
- 判断や却下の理由が素材に無ければ、推し量って補わず「理由は記録に無い」と書く。実行していない検証は「未実行」と書く。決まっていない値は、確定として書かず、何で決まるかと一緒に未解決へ残す。
- 本文に載せるのは、素材の `display` が真のセッションだけである。`source_path` の原文は要約するときにだけ読み、全文も途中の要約も保存しない。
セッション1件につき節を一つ置き、テンプレートの小見出しを残す。当てはまらない節は「該当なし。理由」の一行にする。事実を確かめられない場合は「記録なし」とその範囲を、検証を行っていない場合は「未実行」と理由を書く。段落は最初の文で要点を言う。 -->

<!-- front matter の仕様: make-session-digest は、既存の記録の `input_hash` を新しい素材の値と比べて、書き直すかを決める。
     `target_date`、`input_hash`、`session_count`、`sessions` の各値は、素材が与える値をそのまま置き、分からない値を推測で埋めない。key を足したり外したりしない。
     `generator.model` は実際に要約した model ID、`prompt_ref` はこの型の名前である。
     `tags` に入れてよいのは、利用者が設定か依頼で明示した公開可能な別名だけで、表記を変えない。原文から顧客名、repository 名、案件名を推測して入れない。明示が無ければ空配列にする。 -->

<対象日に何件のセッションで何が進み、何が決まり、何が残ったか。翌日どこから再開できるか>

## <source の表示名>（<不透明化済み source_id>）

### 達成したこと

<このセッションで完了した成果。何がどう変わったか>

### 変更した対象

<変更の種類。対象実装、設定、テスト、資料など>

### 採用した判断と理由

<選んだ判断と、そう決めた理由>

### 却下した選択肢

<検討して採らなかった案と、採らなかった理由>

### 実行した検証と結果

<実行した検査やテストと、その結果>

### 未解決事項

<残った問い、失敗、保留と、何で決まるか>

### 次にやること

<このセッションの続きとして次に行う作業>
