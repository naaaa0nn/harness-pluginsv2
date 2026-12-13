# ソース: Google Docs（Google Meet の Gemini 議事録）

## 使う MCP

| 用途 | ツール |
|---|---|
| 一覧 | `search_files`（Google Drive） |
| 本文 | `read_file_content` |
| 付随情報 | `get_file_metadata` |

## 対象日で絞る

Drive の検索は候補を見つけるために使う。会議と編集は別の日になり得るので、既定では `mimeType = 'application/vnd.google-apps.document'` で検索し、タイトルの手掛かり（`Notes by Gemini`、`のメモ`、会議名）で議事録の候補を選ぶ。ページが分かれる場合は候補を最後まで確認する。

本文や会議記録で開催日時を確認し、設定の `timezone` における対象日の 0:00 から翌日 0:00 の直前までに入るものを収集する。作成・更新日時は候補を探す手掛かりにできる。開催日時が確認できず対象日を判定できない候補は未確認として報告する。

`collect.sources.google_docs.drive_query` があれば、その条件で候補の範囲を絞る。編集日時や対象フォルダを指定した場合、候補から漏れ得る範囲を報告する。

| front matter | 取得元 |
|---|---|
| `source_id` | Drive のファイル ID |
| `url` | `viewUrl` |
| `title` | ファイル名 |
| `occurred_at` | 確認した会議の開催日時 |
| `attendees` | 本文の参加者セクションの記載どおり。補完も推定もしない |
| `source_updated_at` | `modifiedTime` |

## 文字起こし

Gemini の議事録では、要約と文字起こしが同一 Doc の別セクションにある場合と、別ファイルにある場合がある。どちらなのかは、収集のたびに取得した実物の構造を見て決める。

- 同一 Doc の別セクションなら、見出し境界で機械的に分割し、文字起こし側を `--transcript-file` へ渡す。
- 別ファイルなら、そのファイルを独立に取得して `--transcript-file` へ渡す。

どちらの場合も、分割は構造の境界での機械的な振り分けに限る。内容を読んで取捨選択すると抽出になり、それはこの skill の責務ではないからである。

`collect.transcript: false` の設定、または `--no-transcript` 指定のときは取得しない。その場合は `omitted` へ `transcript` を足す。

## 落ちるもの（`omitted` へ記録する）

| 値 | 意味 |
|---|---|
| `comments` | Docs のコメントを取っていない |
| `images` | 埋め込み画像を落としていない |
| `suggestions` | 提案モードの差分を取っていない |

## 既知の制約

- markdown 変換でコメントのアンカー位置・セル結合は失われる。`fidelity: markdown-lossy` の宣言で表明する。
- 録画がある場合は `recording_url` に URL だけを入れ、動画本体は取らない。
- Drive が未接続なら、Google Docs の収集だけをスキップして理由を報告に残し、ほかのsourceの収集を続ける。
