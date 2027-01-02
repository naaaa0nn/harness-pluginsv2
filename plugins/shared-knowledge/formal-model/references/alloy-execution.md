# Alloy の実行

## CLI で対象の検査を走らせる

Alloy 6 は JDK 17 以上で動く一つの jar である。CLI は 6.2 から使える。次のコマンドは全 command を走らせ、各 command の SAT と UNSAT を一行ずつ出す。

```sh
java -jar org.alloytools.alloy.dist.jar exec -t none -o "$(mktemp -d)" <model.als>
```

ほかの資料の例にある `alloy` は、`java -jar org.alloytools.alloy.dist.jar` を指す。6.2.0 では、結果が `expect` と違うと 0 以外で終わる。使える引数は Alloy の version で変わるので、`alloy help` で確かめる。

**`-o` には、毎回、新しい空のディレクトリを指定し、`-f` を付けない。**

- **`-f` は、中身のある出力先を、中のファイルごと消して作り直す。** モデルのある場所を指定すると、モデルも消える。`-f` が無ければ、中身のある出力先は拒まれる。
- **`-o` を省くと、対象の repository に検証の出力が混ざる。** 実行したディレクトリに、形式モデル名のディレクトリと `receipt.json` ができる。

反例を業務の担当者と図で見ながら話すときは、`gui` で開いて可視化する。

## 範囲と実行器の制約を確かめる

ステップ数を書かない command の探索は `1..10 steps` である。必要な実行列が入る明示の上限を使う。ステップ数の上限なし（`1.. steps`）の検査は、完全な形式モデル検査に対応するソルバーを使う。6.2.0 の同梱の SAT ソルバーは、この指定では `Bounded engines do not support complete model checking` で止まる。対応するソルバーを使えない場合は、有限の範囲での結果とステップ数の上限を報告する。数える値が整数のビット幅に収まることを確かめる。`4 Int` の範囲は -8〜7 である。
