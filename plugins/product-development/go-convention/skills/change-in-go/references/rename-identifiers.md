# 識別子を改名した後に残る名前をどう探すか

どの道具も、今の `GOOS`、`GOARCH`、tag の組に入るファイルだけを見る。配る組ごとに走らせる。結果は Go 1.27.3、`golang.org/x/tools` v0.54.0、gopls v0.25.0、staticcheck v0.8.2 で確かめた。

## 名前は gopls で変え、残りを検索する

`gopls rename -w <ファイル:行:列> <新しい名前>` かエディタで変える。参照をたどり、[コンパイルエラーを起こしうる変更を見つけて断る](https://go.dev/gopls/features/transformation)。

gopls で構造体のフィールド `Status` を `State` に改名して試した。

| 所 | 結果 |
|---|---|
| 同じ組に入るコードと `_test.go` | 変わった |
| コメント、SQL の文字列、template | 古い名前のまま残った |
| 別の `GOOS` と tag のファイル | 残った。その組でビルドすると落ちた |
| JSON のタグが無い項目の出力 | 黙って `State` に変わった |

改名後に、古い名前を文字列で検索する。表に挙げたファイルに加え、別の `GOARCH` のファイルも確認する。業務の語が変わったなら、エラーの理由コード、ログの属性、資料も同じ語にする。外へ出ている名前は、段階を踏んで変える（[API の項目](migrate-public-callers.md#api-の項目名は新旧の両方を通す期間を置く)、[公開した package](migrate-public-callers.md#公開した-package-は非推奨にしてから移行する)）。
