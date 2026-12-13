# Slack保存工程

発言は、保存先のバケットに分けて書く。チャンネルの投稿はチャンネルIDのバケットへ、直接メンション、グループメンション、本人の発言から見つけたスレッドは `thread-<channel_id>-<thread_tsの数字>` のバケットへ入れる。

発言は1行1 JSONで一時ファイルへ書く。`ts`、`permalink`、取得結果で確認した所属の `channel_id` は必須で、スレッドの返信には親の `thread_ts` も渡す。本文は整形しない。

```jsonl
{"channel_id":"C1","ts":"1788566401.000001","user":"U123","text":"親の発言","permalink":"https://example.slack.com/archives/C1/p1788566401000001"}
{"channel_id":"C1","ts":"1788566402.000002","thread_ts":"1788566401.000001","user":"U456","text":"返信","permalink":"https://example.slack.com/archives/C1/p1788566402000002","matched":"mention_direct"}
```

計画の保存操作の `id` と `bucket` を渡す。スレッドの例では、`merge-thread-refs` が返した参照を `--thread-ref` に、`read-matched-threads` のバケット指定を具体化した値を `--bucket` に渡す。チャンネル投稿では `--thread-ref` は不要で、計画が返した固定の `bucket` を使う。

```bash
python3 scripts/message.py append --config "$CONFIG" \
  --operation-id read-matched-threads --bucket thread-C1-1788566401000001 \
  --target-date 2026-09-05 --messages-file /tmp/msgs.jsonl \
  --thread-ref '{"channel_id":"C1","thread_ts":"1788566401.000001"}' \
  --label "#dev" --omitted "files,reactions"
```

この例は `C1` を収集範囲に含む設定で、計画にスレッド読み取りがある場合のもの。`check` と `append` は保存操作と参照を計画に照合する。`append` は発言の所属が保存操作のチャンネルや参照のスレッドと一致しない場合にも、終了コード `2` を返す。親の発言で `thread_ts` が無ければ、`ts` を照合する。

`ts`で統合して時系列に並べる。同tsの編集は旧レコードを`versions`へ保持する。明示的な削除通知は必須項目に `"deleted":true` を加えて渡し、保存済み本文を保持したtombstoneにする。入力に無いだけのレコードは保持する。各実行で指定対象日の全範囲（スレッドは取得可能な全返信）を再取得する。指定外の過去日は更新しない。APIが返さない編集・削除は反映できず、現行snapshotの保証はしない。保存directoryの排他とredo journalで本文・台帳を同期し、中断後は次のcheck/append時に回復する。

## 既知の認証情報フォーマットの自動redaction

`collect.credential_redaction`（既定`true`）が有効なとき、`message.py append`は取得した各メッセージの本文を、既知の認証情報フォーマットに機械的・決定的に一致するかどうかだけで検査する。本文の意味を読んで、機密かどうかを見極めることはしない。

一致するフォーマット: PEM秘密鍵ヘッダー（`-----BEGIN ... PRIVATE KEY-----`）、GCPサービスアカウントJSONの鍵の組（`"type":"service_account"` + `"private_key"` + `"client_email"` が揃う）、AWS Access Key ID（`AKIA[0-9A-Z]{16}`）、GitHub/Slackのトークン形式。

一致したメッセージは、その1件だけ本文を`[REDACTED: possible credential material — see original]`へ差し替え、`permalink`はそのまま残す（`permalink`は元々必須なので消えない）。この判定は1メッセージの中で完結する決定的な処理なので、一致してもスキャンを止めず、利用者へ確認も求めず、他のメッセージと他のバケットの処理を続ける。

これは「意味で伏せない」に対するただ一つの例外である。「これは機密っぽい」という意味の判断で伏せることはしない。意味の判断には検出漏れが避けられず、伏せたから安全だという誤った安心を与えるからである。ここで行うのは固定フォーマットへの文字列一致だけで、判断も停止も挟まないので、意味で伏せる処理とは別物である。

一致したメッセージが1件以上あるバケットは、front matterの`redacted`が`true`になる。`message.py append`の出力`counts.credential_redacted`がそのバケットでの一致件数であり、SKILLはこれを合算して報告する。

## 保存先

保存先はgit管理下に置かない。設定で無効にした対象は取らない。
