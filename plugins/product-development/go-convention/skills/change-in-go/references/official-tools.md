# 変え続ける時に使う Go の道具と、見逃すもの

どの道具も、今の `GOOS`、`GOARCH`、tag の組に入るファイルだけを見る。配る組ごとに走らせる。結果は Go 1.27.3、`golang.org/x/tools` v0.54.0、gopls v0.25.0、staticcheck v0.8.2 で確かめた。

## 使われないコードは、unused と deadcode で候補を挙げる

| 道具 | 挙げるもの | 見逃すもの、取り違えるもの |
|---|---|---|
| `unused`（`golangci-lint`） | package の中で使われない、非公開の識別子 | 公開した識別子 |
| [`deadcode`](https://pkg.go.dev/golang.org/x/tools/cmd/deadcode)（`golang.org/x/tools/cmd/deadcode`） | どの `main` からも届かない関数とメソッド。公開したものも挙げる | 使われない型と定数。生成コードは既定で挙げない。`main` の無い package だけを渡すと動かない |

- **`deadcode ./...` と `deadcode -test ./...` の両方を走らせる。** 前者だけに出る関数は、テストからしか呼ばれていない。残る理由が分からない関数は、`-whylive=<関数>` で `main` からの経路を見る。
- **一つの組で「届かない」と出ても、別の組では呼ばれうる。** macOS で挙がった関数が、`_linux.go` から呼ばれていた。
- **`deadcode` はアセンブリと `go:linkname` 経由の呼び出しを検出しない。** リフレクションを保守的に解析するため、名前で呼ぶコードがあると、実際には呼ばれないメソッドも `deadcode` の報告から漏れる（[作者の説明](https://go.dev/blog/deadcode)）。

## 名前は gopls で変え、残りを検索する

`gopls rename -w <ファイル:行:列> <新しい名前>` かエディタで変える。参照をたどり、[コンパイルエラーを起こしうる変更を見つけて断る](https://go.dev/gopls/features/transformation)。

gopls で構造体のフィールド `Status` を `State` に改名して試した。

| 所 | 結果 |
|---|---|
| 同じ組に入るコードと `_test.go` | 変わった |
| コメント、SQL の文字列、template | 古い名前のまま残った |
| 別の `GOOS` と tag のファイル | 残った。その組でビルドすると落ちた |
| JSON のタグが無い項目の出力 | 黙って `State` に変わった |

変えた後に、古い名前を文字列で検索する。

## 古い書き方は go fix で直す

先に `go fix -diff ./...` を読み、振る舞いを変える差分とは分ける。[Go 1.26 で作り直された](https://go.dev/blog/gofix)コマンドである。

- `go.mod` かファイルの build 制約が求める版で使える書き方だけを勧める。
- 生成コードは直さない。生成元を直す。
- 直しが次の直しを生むので、差分が出なくなるまで走らせる。二つの修正が重なると、`go fix` は片方を適用せず、そのことを報告する。

## 公開した関数は、非推奨の印と go fix で呼び手を移行する

```text
// Lend は、上限を既定で渡して貸す。
//
// Deprecated: 上限を渡す [LendWithLimit] を使う。
//
//go:fix inline
func Lend(n int) bool { return LendWithLimit(n, 5) }
```

1. 古い関数を、新しい関数を呼ぶだけの本体にする。
2. doc コメントに、[`Deprecated:` で始まる段落](https://go.dev/wiki/Deprecated)を置き、代わりを書く。知らせるのは `staticcheck` の [SA1019](https://staticcheck.dev/docs/checks/#SA1019) で、`go vet` は何も言わない。
3. [`//go:fix inline`](https://go.dev/blog/inliner) を付けると、Go 1.26 以降を使う呼び手は、`go fix ./...` で自分のコードの呼び出しを書き換えられる。`api.Lend(n)` は `api.LendWithLimit(n, 5)` に変わり、`var F = api.Lend` のように値として使う所は残った。
4. 消すのは[新しいメジャーバージョン](https://go.dev/doc/modules/major-version)にする。[v2 以降は module path の末尾に `/v2` のような番号が付く](https://go.dev/ref/mod#major-version-suffixes)ので、相手は import の path を変えることになる。v0 から v1 へ上げる時は、path は変わらない。
