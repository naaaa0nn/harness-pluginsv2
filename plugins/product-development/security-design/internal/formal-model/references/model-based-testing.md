# 形式モデルと実装でトレースを再生する

**検証した形式モデルから期待結果を書き出し、同じ入力で実装の結果と比べる。** 決まりが複数の結果を許す場面では、モデルが選んだ一つとの一致でなく、許される結果のどれかであることを確かめる。 受理・拒否と拒否理由は遷移の結果として残す。書き出す処理は形式モデルの出力を変換するだけにし、判定を計算し直さない。決まりの正しさは、業務を決める人が合意した具体例とモデルの結果を照らして確かめる。

## トレースの形

各トレースに生成元、初期状態と一手以上の操作を置く。一手ごとに操作名、引数、受理・拒否、拒否理由、操作後の状態を記録する。拒否でも操作後の状態を記録する。貸出を断り、貸出中の本が変わらない一手は、たとえば次の形になる。複数手なら `steps` に順に並べる。

```json
{
  "source": "Alloy",
  "start": [1, 2],
  "steps": [
    {"op": "Borrow", "book": 3, "accepted": false, "reason": "loan_limit_reached", "held": [1, 2]}
  ]
}
```

以下の例では、一人が借りられるのは二冊までとする。すでに借りている本を借りようとしたら、上限にも達していても二重貸出を理由に断る。借りていない本の返却も断る。

## Alloy で範囲内の一手を列挙する

**関係と組み合わせを調べるなら、前の状態・操作・後の状態を一つの関係に置く。** 次の例では三冊から選び、最初に借りている冊数を二冊以下とする。`cases` の解一件を一手のトレースに変換する。`outcome` を受理・拒否と理由に、`held` と `next` を初期状態と操作後の状態に変換する。

```alloy
abstract sig Book {}
one sig B1, B2, B3 extends Book {}
abstract sig Op {}
one sig Borrow, Return extends Op {}
abstract sig Outcome {}
one sig Accepted, AlreadyBorrowed, LoanLimitReached, NotBorrowed extends Outcome {}

one sig Step {
  held, next: set Book,
  op: one Op, book: one Book, outcome: one Outcome
}

fact {
  #Step.held <= 2
  Step.op = Borrow implies
    (Step.book in Step.held implies Step.outcome = AlreadyBorrowed
      else (#Step.held >= 2 implies Step.outcome = LoanLimitReached
        else Step.outcome = Accepted))
  Step.op = Return implies
    (Step.book in Step.held implies Step.outcome = Accepted
      else Step.outcome = NotBorrowed)
  Step.outcome != Accepted implies Step.next = Step.held
  Step.outcome = Accepted and Step.op = Borrow implies Step.next = Step.held + Step.book
  Step.outcome = Accepted and Step.op = Return implies Step.next = Step.held - Step.book
}

neverOver: check { #Step.next <= 2 } for 5 expect 0
cases: run {} for 5 expect 1
```

```sh
alloy exec -q -c neverOver -t none -o alloy-check lending.als
alloy exec -q -c cases -r 0 -t json -o alloy-cases lending.als
```

`-r 0` で指定範囲の解を列挙する。前の状態の制約だけでは、初期状態からは到達できない状態も入りうる。到達可能性が要件なら別に確かめる。Alloy 6.2.0 では、時相モデルの `var` を含む実行列をこの方法で全件列挙できず、変化する集合も JSON に現れない。時相モデルを併用する場合、書き出しには同じ決まりを参照する一手の関係を用意する。

## Quint で操作を重ねた列を生成する

**回数の推移や長い操作列を調べるなら、`quint run --mbt` で操作と引数を記録する。** `--mbt` は実験的な機能である。最初の状態を初期状態、以降の状態を各操作の結果として変換する。後続状態の `mbt::actionTaken` と `mbt::nondetPicks` から操作名と引数を取る。空の `reason` は受理を表す。

```quint
module lending {
  val books = 1.to(3)
  var held: Set[int]
  var reason: str

  action init = all { held' = Set(), reason' = "" }

  action Borrow = {
    nondet book = oneOf(books)
    val refusal = if (book.in(held)) "already_borrowed"
                  else if (held.size() >= 2) "loan_limit_reached" else ""
    all {
      reason' = refusal,
      held' = if (refusal == "") held.union(Set(book)) else held
    }
  }

  action Return = {
    nondet book = oneOf(books)
    all {
      reason' = if (book.in(held)) "" else "not_borrowed",
      held' = held.exclude(Set(book))
    }
  }

  action step = any { Borrow, Return }
  val neverOver = held.size() <= 2
}
```

```sh
mkdir -p quint-cases
quint run lending.qnt --main=lending --mbt --invariant=neverOver \
  --seed=0x1 --max-steps=10 --max-samples=50 --n-traces=50 \
  --out-itf='quint-cases/{seq}.itf.json'
```

シード、試行数、ステップ数、実行器の版を固定し、実際に通った異なる（前の状態、操作、引数）の組を数える。結果はその範囲の一致を示す。試行数だけでは組の網羅は分からない。

## 両方のモデルを使う場合

問いに応じて Alloy、Quint の片方または両方を選び、一つのテストで同じ形のトレースを再生する。両方が同じ決まりを含む場合は、どちらが出したトレースかを残し、両方の期待結果を比較に使う。一方の決まりだけを変えて同じ入力で結果が食い違えば、実装はいずれかのトレースで失敗する。

## 見つけた失敗をモデルで再生する

修正前に、見つけた一件の初期状態、操作と引数、各手の観測結果を、失敗を再現できる長さまで縮めて残す。受理・拒否とその理由、操作後の状態を比較に使う。並行する操作は、主体ごとの読み取りと保存を分け、実際に観測した順に並べる。モデルの操作、引数、状態、遷移の単位で表せるかを先に確認する。ロック待ちや分離レベルに依存する動きをモデルに置いていなければ、その失敗は範囲外である。

- **Quint。** 操作を引数つきの `action` にし、初期状態から観測順に `run` でつなぎ、各手の観測結果を検査する。再生する `run` を `quint test` で動かす。以前に返した本など、観測されない状態は、操作を続けて動かすモデルが保持する。
- **Alloy。** 一手の `run` に前の状態、操作と引数、観測した結果と後の状態を固定し、SAT であればモデルがその一手を許すと読める。観測されない状態は、前の一手でモデルが出した値を次の一手に渡す。観測と両立する内部状態が複数あり、その違いが後の結果に効くなら、候補を引き継ぐか、状態をつないで列全体を一つの `run` で調べる。

範囲内で再生できたら、モデルが認めたか、最初に食い違った手はどれかを記録する。範囲外なら、何を表せなかったかを書く。たとえば識別子の範囲を広げて再生し直すと、当初は範囲外だった失敗がコードの誤りと分かる場合がある。実行器のエラーや時間切れは、再生の未確認として扱う。
