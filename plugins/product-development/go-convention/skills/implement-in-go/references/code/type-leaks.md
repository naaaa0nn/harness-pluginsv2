# 型の漏れと、検証していない値を止める

**Go には sum type が無く、分岐の漏れ、ゼロ値、共有した中身の書き換え、捨てた結果を、コンパイラが黙って通す。その弱点を、型の定義とパッケージの配置だけで判定できる検査で補う。** 次の順で、早く止まる形を選ぶ。

1. **interface のメソッドにする。** 具象型ごとに異なる振る舞いは、sum type のメソッドに置く。具象型かメソッドを足すと、すべての具象型が interface を満たすまでコンパイルが通らない。
2. **型 switch にする。** sum type の外で具象型ごとに変換するとき（応答や行への変換など）に使う。漏れは `gochecksumtype` が止める。
3. **封じた値の `switch` か、package 変数の対応表にする。** 列挙の値ごとに保持するデータが変わらないときに使う。漏れは `closedtypes` が止める。

「封じた値」は、この module で宣言した、非公開フィールドだけを一つ以上持つ struct 型の列挙の値である。`closedtypes` は、型を宣言したパッケージに同じ型の package 変数が二つ以上あれば、列挙として扱う。別のパッケージから検査するときは公開変数だけを数える。

型 switch で具象型をすべて列挙しても、インターフェース自体が `nil` なら具象型の `case` に一致しない。封じた値の `switch` で列挙の値をすべて並べても、ゼロ値は残る。どちらの `switch` にも `default` を書いて error を返す。

`closedtypes` は、既存の lint が扱わない漏れを検査する（[導入](tooling.md#型の漏れの検査)）。

| 止めるもの | 例 |
|---|---|
| usecase が、読んだ集約の状態を見て判断する | `usecase/command` での `l.(type)`、`l.(loan.Returned)`、`l.Status() == loan.StatusReturned` |
| 封じた値の漏れ | `Status` の `switch` か対応表に、`StatusLost` が無い。`if s == A` と `else if s == B` を並べて分ける。`switch s.v` と、包んだ項目で分ける |
| 知らない値を成功にする | error を返す関数の `switch` に `default` が無い、`default` で `return 0, nil` |
| `gochecksumtype` に見えない分岐 | `switch any(l).(type)` |
| 元の値まで変わる書き換え | 状態の型のポインタレシーバ、`l.version++`（`l` がポインタ）、複製していない `next.notes[k] = v` |
| 次の状態か業務イベントを捨てる | `l.Extend()` だけの行、`next, _ := l.Extend()`、`_, err := l.Return()`。業務イベントは、`domain/event` に置いた型を見る |
| 業務イベントの型の名前が `Event` で終わらない | `domain/event` の `type ItemLent struct`。[対象と過去形](../model/aggregate-shape.md#イベント)が正しいかは見ない |
| 検証を通っていない値 | `var id loan.BorrowerID`、`loan.Status{}`、`map` に存在しないキーを comma-ok なしで読む式 |
| 業務の型の、固有でない定番のメソッド | `domain` と `vo` の `String`、`Format`、`IsZero`、`Equal`、`Compare`、`Validate`、`LogValue`、`Scan`、`MarshalJSON`、`UnmarshalText` など |
| 書き忘れると不正な値が残る項目 | `Receipt{Status: s}` に、値オブジェクトか sum type の `Borrower` が無い |
| sum type の `nil`、型アサーションでの分岐、ポインタ、外での埋め込み | `return nil`、`append(ls, nil)`、`l.(OnLoan)`、`var l Loan = &Lost{}` |
| 復元の漏れ | `repository`、`query`、`config`、`cmd`、`app` で、`New*`、`Parse*`、`Restore*` の error を、受けた直後の `if` で `errors.Stored` に通さない |
| 封じ損ね | `domain` で二つ以上の型が満たす、非公開のメソッドの無い interface。`//sumtype:decl` の無い sum type、`const` で作った列挙、封じた値への代入 |

正しい書き方は止めない。複製した値の項目だけを変える `next := l; next.version++`、`Clone` した map への書き込み、`domain` と `vo` の外の、`UnmarshalText` などのポインタレシーバ、失敗と一緒に返す空の値、拒むために比べる空の値（`slices.Contains(ids, BorrowerID{})` を含む）、具象型のまま使うポインタ、省略可能な文字列・回数・ポインタのフィールドを省略した `log.Operation{Name: n}` である。`error` を基にした閉じた interface は、網羅分岐に使わないので検査対象にしない。

usecase の検査が止めるのは、集約（次の状態を返すコマンドを持つか、リポジトリが返す型）を分ける所と、そのメソッドかリポジトリが返した封じた値を比べる所だけである。コマンドの結果、集約が返した「次にすること」、入力の種類、ID の比較、`(Result, bool)` の分岐は通し、`usecase/query`、`query`、`handler`、`repository` での変換も通す。

保存値や設定値の復元を検査するときは、値を生成する関数の結果をそのまま返すだけの非公開関数を許可する。代わりに、その非公開関数の呼び出し側を検査する。

次は見つけられないので、レビューで見る。

- usecase での `if l.IsReturned()` と、bool を組み合わせた条件。業務の判断かを、型の形で見分けられない。
- 定番でない名前の、固有でないメソッド。`ToText()` や、包んだ値を呼び直すだけの `Before()` など。[見分け方](../model/domain-model.md#値オブジェクトにはその値に固有のメソッドだけを置く)で確かめる。
- 回数や文字列のフィールドの省略。ゼロ値が業務上有効かは型から判定できない。
- 一つだけの `if s == StatusLost`（usecase の外）と、error を返さない関数の `default`。
- `make([]T, n)` の空の要素。`append` で作れば生じない。
- 代入だけで中身を共有した map と slice を、別の変数や関数を通して書き換える所。`maps.Clone` で複製した map の中の slice のように、入れ子で共有した中身を書き換える所。
- 別の module の型と、生成したコード。`_test.go` では、宣言の形、`switch` と対応表の漏れ、封じた値への代入、ポインタ、埋め込みだけを見る。
