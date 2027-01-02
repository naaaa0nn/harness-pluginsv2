# 公開 API と Go 関数を呼び手の互換性を保って変える

## API の項目名は、新旧の両方を通す期間を置く

**要求では新旧どちらの名前も受け、応答の新しい項目は、受け手が知らない項目を無視すると確かめてから、古い項目に並べて足す。** 知らない項目を拒む受け手がいるなら、新しい応答は別のバージョンの API で返す。[ProtoJSON のパーサーは、知らない項目を既定で拒む](https://protobuf.dev/programming-guides/json/)。要求に両方が来て値が違えば「入力が不正」で断る。一方を黙って選ぶと、送り手が誤りに気づけない。

古い名前を消すのは、使う相手がいないと呼び出しの記録で確かめた後である。送信済みのイベントは、保存期間が過ぎるまで古い名前で届く。proto では、バイナリ形式は項目の番号で読むので改名しても通るが、JSON の名前と生成コードの識別子は変わる。

## 公開した package は、非推奨にしてから移行する

**公開した関数の引数は変えず、新しい関数を足す。** [呼び手を壊さずにシグネチャを変える方法は無い](https://go.dev/blog/module-compatibility)。可変長の引数を足しても、関数を値として使う相手が壊れる。

`go fix` と `staticcheck` は、今の `GOOS`、`GOARCH`、tag の組に入るファイルだけを見る。配る組ごとに走らせる。結果は Go 1.27.3 と staticcheck v0.8.2 で確かめた。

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
