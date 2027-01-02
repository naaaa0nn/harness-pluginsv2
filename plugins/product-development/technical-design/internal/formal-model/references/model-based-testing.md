# 形式モデルの期待結果を実装で照合する

**検証した形式モデルから期待結果を書き出し、同じ入力で実装の結果と比べる。** 決まりが複数の結果を許す場面では、モデルが選んだ一つとの一致でなく、許される結果のどれかであることを確かめる。 受理・拒否と拒否理由は遷移の結果として残す。書き出す処理は形式モデルの出力を変換するだけにし、判定を計算し直さない。決まりの正しさは、業務を決める人が合意した具体例とモデルの結果を照らして確かめる。

## トレースの形

各トレースに生成元、初期状態と一手以上の操作を置く。一手ごとに操作名、引数、受理・拒否、拒否理由、操作後の状態を記録する。拒否でも操作後の状態を記録する。貸出を断り、貸出中の蔵書が変わらない一手は、たとえば次の形になる。複数手なら `steps` に順に並べる。

```json
{
  "source": "Alloy",
  "start": [1, 2],
  "steps": [
    {"op": "Borrow", "item": 3, "accepted": false, "reason": "loan_limit_reached", "held": [1, 2]}
  ]
}
```

以下の例では、一人が借りられるのは二冊までとする。すでに借りている蔵書を借りようとしたら、上限にも達していても二重貸出を理由に断る。借りていない蔵書の返却も断る。

## Alloy で範囲内の一手を列挙する

**関係と組み合わせを調べるなら、前の状態・操作・後の状態を一つの関係に置く。** 次の例では三冊から選び、最初に借りている冊数を二冊以下とする。`cases` の解一件を一手のトレースに変換する。`outcome` を受理・拒否と理由に、`held` と `next` を初期状態と操作後の状態に変換する。

```alloy
abstract sig Item {}
one sig I1, I2, I3 extends Item {}
abstract sig Op {}
one sig Borrow, Return extends Op {}
abstract sig Outcome {}
one sig Accepted, AlreadyBorrowed, LoanLimitReached, NotBorrowed extends Outcome {}

one sig Step {
  held, next: set Item,
  op: one Op, item: one Item, outcome: one Outcome
}

fact {
  #Step.held <= 2
  Step.op = Borrow implies
    (Step.item in Step.held implies Step.outcome = AlreadyBorrowed
      else (#Step.held >= 2 implies Step.outcome = LoanLimitReached
        else Step.outcome = Accepted))
  Step.op = Return implies
    (Step.item in Step.held implies Step.outcome = Accepted
      else Step.outcome = NotBorrowed)
  Step.outcome != Accepted implies Step.next = Step.held
  Step.outcome = Accepted and Step.op = Borrow implies Step.next = Step.held + Step.item
  Step.outcome = Accepted and Step.op = Return implies Step.next = Step.held - Step.item
}

neverOver: check { #Step.next <= 2 } for 5 expect 0
cases: run {} for 5 expect 1
```

```sh
cases=$(mktemp -d)   # 一手の解を書き出す所
alloy exec -q -c neverOver -t none -o "$(mktemp -d)" lending.als
alloy exec -q -c cases -r 0 -t json -o "$cases" lending.als
```

`-r 0` で指定範囲の解を列挙する。前の状態の制約だけでは、初期状態からは到達できない状態も入りうる。到達可能性が要件なら別に確かめる。Alloy 6.2.0 では、時相モデルの `var` を含む実行列をこの方法で全件列挙できず、変化する集合も JSON に現れない。時相モデルを併用する場合、書き出しには同じ決まりを参照する一手の関係を用意する。

## Quint で操作を重ねた列を生成する

**回数の推移や長い操作列を調べるなら、`quint run --mbt` で操作と引数を記録する。** `--mbt` は実験的な機能である。最初の状態を初期状態、以降の状態を各操作の結果として変換する。後続状態の `mbt::actionTaken` と `mbt::nondetPicks` から操作名と引数を取る。空の `reason` は受理を表す。

```quint
module lending {
  val items = 1.to(3)
  var held: Set[int]
  var reason: str

  action init = all { held' = Set(), reason' = "" }

  action Borrow = {
    nondet itemId = oneOf(items)
    val refusal = if (itemId.in(held)) "already_borrowed"
                  else if (held.size() >= 2) "loan_limit_reached" else ""
    all {
      reason' = refusal,
      held' = if (refusal == "") held.union(Set(itemId)) else held
    }
  }

  action Return = {
    nondet itemId = oneOf(items)
    all {
      reason' = if (itemId.in(held)) "" else "not_borrowed",
      held' = held.exclude(Set(itemId))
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

トレースを実装のテストへ渡すときは、`--out-itf` で ITF 形式（JSON）に書き出す。

シード、試行数、ステップ数、実行器のバージョンを固定し、実際に通った異なる（前の状態、操作、引数）の組を数える。結果はその範囲の一致を示す。試行数だけでは組の網羅は分からない。

## 両方のモデルを使う場合

問いに応じて Alloy、Quint の片方または両方を選び、一つのテストで同じ形のトレースを再生する。両方が同じ決まりを含む場合は、どちらが出したトレースかを残し、両方の期待結果を比較に使う。一方の決まりだけを変えて同じ入力で結果が食い違えば、実装はいずれかのトレースで失敗する。
