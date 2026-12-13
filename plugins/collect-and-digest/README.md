# collect-and-digest

**議事録・Slack・エージェントの作業記録を日付で集め、後で元の根拠を確かめながら振り返れる要約にする plugin です。**

## どういう時に使うか

原文の写しや索引が要るときは、出典に合う収集入口を選びます。今週の決定や未決を知りたいときと、今日のセッションごとの作業を知りたいときでは、要約の入口が異なります。

- 「今日の議事録を Notion と Google Docs から集めて」なら `collect-notes`。
- 「指定したチャンネルの今日の発言を、設定した条件で取り込んで」なら `collect-slack`。
- 「今日活動したセッションを索引にして」なら `collect-sessions`。「セッションごとに日報にして」なら `make-session-digest`。
- 「今週の決定と未決を、収集済みの議事録からまとめて」なら `digest`。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「この素材から、指定した読み手向けに手順書を書いて」なら `write-doc`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`collect-notes`](skills/collect-notes/SKILL.md) | 収集元の設定、対象日、対象の議事録 | 日付別の議事録の写し、収集件数と対象外になった出典の報告 |
| [`collect-sessions`](skills/collect-sessions/SKILL.md) | 利用者ごとの設定、対象日、ローカルの Claude Code・Codex セッション | 原文への参照とメタデータだけを持つ非公開の日次索引 |
| [`collect-slack`](skills/collect-slack/SKILL.md) | 取得対象と範囲の設定、対象日、Slack の発言 | 日付別の発言の写しと、対象別の件数・取得範囲の報告 |
| [`digest`](skills/digest/SKILL.md) | 要約の定義、対象期間、日付別の収集物 | 出典付きの期間別 Markdown 資料。照会の依頼なら定義と素材数 |
| [`make-session-digest`](skills/make-session-digest/SKILL.md) | 対象日、非公開の日次索引、出力先 | セッションごとの不透明 ID と短い要約をまとめた日次 Markdown |

収集先や対象の設定は各入口の記入例から確認できます。セッションの日付は、開始日ではなく対象日に活動があったかで決まります。

## 何をしないか

Notion・Google Docs の原本変更と Slack への投稿は収集の範囲外です。指定した素材から期間別要約以外の資料を書く仕事は `write-doc` が扱います。

## ほかの plugin との関係

対象日と非公開索引は `collect-sessions` から `make-session-digest` に渡せます。収集済みの素材が揃っていれば、期間別の `digest` から始められます。

別の資料が必要なら、利用者が選んだ素材と保存先を `write-doc` に渡せます。収集された記録は出典に戻るために使い、資料に載せる内容は使う目的に応じて選びます。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin collect-and-digest
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
