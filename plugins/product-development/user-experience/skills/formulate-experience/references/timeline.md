# 時刻から一日の図を作る

いまと変えた後で、目盛、人の行の順序、役割の名前をそろえる。用事が何日も続くときも、時刻や日付の間隔に比例して出来事を置く。短い操作より、別の用事に戻れなかった時間や、戻れた場面を先に読めるようにする。

[作図スクリプト](draw-timeline.py)に JSON と出力する編集用の図の絶対パスを、引数の順に渡して `python3` で実行する。[SNS の入力例](../../../internal/experience-documents/examples/短い投稿のSNS/.assets/いま.json)の `ticks` は日時と表示の組、`lanes` は人ごとの行、`events` はその人の出来事である。区間は `at` に加えて `until` を置く。文は二行までで、色は `normal`、`warning`、`failed`、`done` から選ぶ。日時は ISO 8601 でそろえる。各図で `--align-with` に相手の日の JSON を渡すと、行の高さもそろう。

[書き出しの規則](../../../internal/wireframe-figure/SKILL.md#図を書き出して画像で確かめる)に従って編集可能な SVG にする。文字が密なら日時を動かさず、用事の判断に必要な場面まで絞る。
