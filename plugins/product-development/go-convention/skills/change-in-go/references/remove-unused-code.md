# 使われていないコードと暗黙に呼ばれるメソッドを消せるか

どの道具も、今の `GOOS`、`GOARCH`、tag の組に入るファイルだけを見る。配る組ごとに走らせる。結果は Go 1.27.3、`golang.org/x/tools` v0.54.0、gopls v0.25.0、staticcheck v0.8.2 で確かめた。

## 使われないコードは、unused と deadcode で候補を挙げる

| 道具 | 挙げるもの | 見逃すもの、取り違えるもの |
|---|---|---|
| `unused`（`golangci-lint`） | package の中で使われない、非公開の識別子 | 公開した識別子 |
| [`deadcode`](https://pkg.go.dev/golang.org/x/tools/cmd/deadcode)（`golang.org/x/tools/cmd/deadcode`） | どの `main` からも届かない関数とメソッド。公開したものも挙げる | 使われない型と定数。生成コードは既定で挙げない。`main` の無い package だけを渡すと動かない |

- **`deadcode ./...` と `deadcode -test ./...` の両方を走らせる。** 前者だけに出る関数は、テストからしか呼ばれていない。残る理由が分からない関数は、`-whylive=<関数>` で `main` からの経路を見る。
- **一つの組で「届かない」と出ても、別の組では呼ばれうる。** macOS で挙がった関数が、`_linux.go` から呼ばれていた。
- **`deadcode` はアセンブリと `go:linkname` 経由の呼び出しを検出しない。** リフレクションを保守的に解析するため、名前で呼ぶコードがあると、実際には呼ばれないメソッドも `deadcode` の報告から漏れる（[作者の説明](https://go.dev/blog/deadcode)）。

## 暗黙に呼ばれるメソッドは、消す前に使う所を探す

明示した呼び出しと、`fmt.Stringer` や `json.Marshaler` を要求する代入や引数は、消せば `go vet ./...` が挙げる。`any` で受ける次の所は挙がらず、出力が黙って変わる。Go 1.27.3 で、非公開の項目だけを持つ struct から消して確かめた。

| 消したメソッド | 渡した先 | 消した後の出力 |
|---|---|---|
| `String` | `fmt.Println`、`%v` | `x` が `{x}` になる |
| `MarshalJSON` | `json.Marshal`、`slog` の JSON の属性 | `"x"` が `{}` になる。error は返らない |

1. その型の値を、`fmt`、`slog`、`json`、template、SQL の引数に渡す所を検索する。その型を項目に持つ struct を渡す所も見る。
2. いまの出力の形を、渡す側の変換で作る。文字列なら `id.Value().String()` を渡す。`MarshalJSON` がオブジェクトを返していたなら、`dto` に同じ形の struct を置く。
3. 出力とログの属性をテストで比べ、消す前と同じ値であることを確かめる。
4. メソッドを消し、`go vet ./...` が挙げた所を直す。

`Scan` と `Value() (driver.Value, error)` を消すなら、実物の DB で保存と読み戻しも通す。
