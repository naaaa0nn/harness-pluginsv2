# 新旧の決まりで答えが変わる場面を列挙する

**同じ場面に新旧の決まりを当て、答えが違う場面を、決めた範囲ですべて機械に出させる。** 新しい決まりだけを検査すると、変えるつもりの無かった場面が変わっても、どの性質にも反しなければ気づかない。

次の例では、全員五冊までの上限を、学生だけ十冊に変える。`intended` には、変えたい場面を、新しい式を見ずに合意から書く。

```alloy
abstract sig Kind {}
one sig General, Student extends Kind {}
one sig Case { kind: one Kind, held: Int } { held >= 0 and held <= 11 }

pred oldLends[k: Kind, n: Int] { n < 5 }
pred newLends[k: Kind, n: Int] { n < (k = Student implies 10 else 5) }
pred intended[k: Kind, n: Int] { k = Student and n >= 5 and n < 10 }

changed: run {
  not (oldLends[Case.kind, Case.held] iff newLends[Case.kind, Case.held])
} for 5 Int expect 1
onlyIntended: check {
  not (oldLends[Case.kind, Case.held] iff newLends[Case.kind, Case.held])
    iff intended[Case.kind, Case.held]
} for 5 Int expect 0
```

```sh
changed=$(mktemp -d)   # 答えが変わる場面を書き出す所
alloy exec -q -c changed -r 0 -t json -o "$changed" rule.als
alloy exec -q -c onlyIntended -t none -o "$(mktemp -d)" rule.als
```

`changed` は、答えが変わる場面を一件ずつ書き出す。この例では、学生が五冊から九冊を借りている五件である。`onlyIntended` は、意図しない変化と、変わるはずなのに変わらない場面の両方を反例にする。`newLends` を全員十冊と書き間違えると、一般の人が五冊以上を借りている場面が反例になる。

- **断る理由があるなら、答えに含める。** 上の例は可否だけを比べる。理由も返す決まりでは、`pred` を、受理か理由を返す `fun` に替え、`iff` を `=` に替えて比べる。可否が同じでも、理由が変われば利用者への応答が変わる。
- **境目の両側と、新旧それぞれの上限を超える値を範囲に入れる。** 整数の幅が足りないと、値があふれる。
- **一手の答えが操作の履歴で変わるなら、同じ操作列を新旧の両方に与え、最初に答えが分かれる手を探す。** 分かれた後は状態も違うので、その後の差は最初の差の結果として読む。
- **範囲を書いて残す。** 差が無いと言えるのは、調べた範囲だけである。

意図した変化だけだったことは、新しい決まりが正しいことを示さない。新しい決まりの[検証](model-evidence.md)は別に行う。
