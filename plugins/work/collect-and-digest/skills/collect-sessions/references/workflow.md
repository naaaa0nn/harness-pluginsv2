# セッション形式と収集契約

## 境界

収集物は非公開索引であり、会話本文の写しではない。`source_ref.path` は後続処理が参照元をその場で読むための非公開の値である。処理間の非公開の機械入力でだけ渡し、利用者向けの stdout 報告や共有資料には原文のパスを含めない。

Claude Codeは`sessionId`を主セッションのnative IDとし、subagentは`sessionId:agentId`で区別する。Codexは`session_meta.payload.id`をrollout固有IDとして使い、`session_id`を主キーにしない。

対象日は各行のUTC timestampを設定timezoneへ変換して判定する。directory名やmtimeから日付を推定しない。

## privacy

- source rootではsession JSONLだけを走査する。
- auth、settings、history、shell snapshotなどを読まない。
- IDは保存先固有saltによるHMACで不透明化する。
- state directoryは0700、ファイルは0600にする。

## 更新

同じsource IDのfingerprintが不変なら`unchanged`、変化したら`updated`。書き込み中の末尾不完全行は保存対象に含めず`provisional`とする。索引の壊れた行やJSONL中間の真にparse不能な行は無視せず停止する。

`state_dir/index.jsonl` は収集履歴を保持する。引き渡す `artifact.index` は、今回の設定で対象日に収集したレコードだけを含む `state_dir/<対象日>.jsonl` を指す。同じ日を再収集したら、その日の索引を今回の収集結果で置き換える。

## 飛ばしたfileの記録

飛ばしたfileは `state_dir/skipped.jsonl` へ `{source, path, reason, observed_at}` を1行1件で記録する。このログは索引の `source_ref.path` と同じく私的な記録なので、原文のpathを成功の報告（`artifact` / `counts`）へ出さない。`artifact.skipped_log` が示すのはこのログ自身の置き場だけである。
