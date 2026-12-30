# 配布済みの依存を新しい情報で調べ直す

**日々の検査の対象は、今配布している成果物の digest に結び付く SBOM または保存したイメージである。** 現在のソースだけを走査すると、利用者が使う旧版の依存に新しく判明した弱点が残る。変更時は採用する依存を検査する。言語固有の解析を使うなら、その解析が覆う対象と判断を区別して数える。

道具の比較は [選ぶ入口](../../select-security-controls/SKILL.md#困りごとから選ぶ) の依存の弱点を扱う節を参照する。次は OSV-Scanner で lockfile と CycloneDX を照合する場合の設定である。2.8.1 で、SBOM と lockfile を合成 DB に照合した。変数は信頼済み DB のディレクトリ、設定ファイル、対象の絶対パスを指す。

```sh
OSV_SCANNER_LOCAL_DB_CACHE_DIRECTORY="$database" \
OSV_SCALIBR_LOCAL_DB_CACHE_DIRECTORY="$database" \
osv-scanner scan source --offline --all-packages --format=json --config "$config" -L "$input"
```

対象 digest、エコシステム、部品数、JSON の advisory、終了コードを照合する。検出は `1`、DB 不在と破損入力は `127`、対象なしは `128` だった。DB がなくても OSV-Scanner の JSON 出力には部品が残り、古くて空の DB を使った場合は OSV-Scanner の終了コードが `0` だった。`--allow-no-lockfiles` は対象なしでも成功する。DB ごとの取得時刻、最大経過時間、対象の件数を独立に確認する。取得時刻は信頼済みの供給側が保持し、再梱包による更新時刻を根拠にしない。PR 側の設定は検出を抑制できるため、設定は信頼済みのものを明示する。

同じ合成 SBOM に対して advisory だけを差し替え、該当する配布版の担当に検出が届くことを確かめる。別のテストケースで、DB が鮮度の条件を満たさないか、部品数が期待件数と一致しない場合に、検査不能の通知が届くことを確認する。担当者が決めるのは、影響、例外、許容する未確認期間、修正順。欠落は SBOM の生成・保管、DB 更新、スキャンの判定の該当箇所を直す。
