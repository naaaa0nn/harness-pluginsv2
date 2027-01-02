# 実装の実行記録を形式モデルに照らす

**実装を動かして操作と結果を記録し、形式モデルがその記録を説明できるかを調べる。** [モデルが書き出した期待結果との比較](model-based-testing.md)は、モデルが選んだ操作列しか試さない。逆向きに調べると、同時実行で実際に起きた順序と結果を、モデルが許すかが分かる。

たとえば、上限が二冊の借り手が一冊を借りていて、二台の端末から同時に一冊ずつ借りる。片方が上限で断られた記録は、モデルの操作を一つずつ並べて説明できる。両方が借りられた記録は、どう並べても説明できない。

テストが合格した実行も対象にする。テストは書いた期待だけを見るので、ありえない組み合わせに気づかない場合がある。たとえば、片方の端末は「上限に達した」と応答したのに、二冊とも貸出中の行が残る。

## 記録するもの

- **操作ごとに、操作名、引数、受理か拒否か、拒否理由を残す。** 全部の操作が終わった後の状態も、別の接続から読んで残す。
- **操作を呼ぶ直前と、応答を受け取った直後に、共通の一つの通し番号を付ける。** 端末ごとの時計は、ずれると順序を誤る。応答を記録へ書いた順は、確定した順とは限らない。
- **先に終わった操作は、その後に始まった操作より前に置く。重なった操作の順は決めず、モデルに探させる。** 確定した順を推測して書くと、正しい実行を誤りと判定する。
- **競合で断った操作も、状態を変えない結果として残す。** モデルには、ほかの操作と重なったときだけ起こる一手として足す。
- **成否が分からない操作も、分からないと印を付けて残す。** 失敗と決めて記録から外すと、残った状態を説明できなくなる。
- **記録を人の手で直さない。** 変換は項目の名前と形だけにし、モデルに合わせて操作を足したり除いたりしない。

読み取りと確定を分けたモデルでは、応答に現れない読み取りの時点もモデルに選ばせる。

## Quint で説明できる順序を探す

次の例は、上限が二冊で、借り手が一人のモデルである。

```quint
module lending {
  var held: Set[int]
  var reason: str
  action init = all { held' = Set(), reason' = "" }
  action borrow(i: int): bool = {
    val refusal = if (i.in(held)) "already_borrowed"
                  else if (held.size() >= 2) "loan_limit_reached" else ""
    all { reason' = refusal, held' = if (refusal == "") held.union(Set(i)) else held }
  }
  action giveBack(i: int): bool = all {
    reason' = if (i.in(held)) "" else "not_borrowed",
    held' = held.exclude(Set(i)),
  }
}
```

記録を `events` と `finalHeld` に変換する。`replay` は、まだ使っていない操作を一つ選んでモデルを進め、答えが記録と違えば、その先へ進まない。

```quint
module observed {
  import lending.* from "./lending"
  type Event = { id: int, op: str, item: int, reason: str, started: int, ended: int }
  pure val events: Set[Event] = Set(
    { id: 1, op: "Borrow", item: 1, reason: "", started: 1, ended: 2 },
    { id: 2, op: "Borrow", item: 2, reason: "loan_limit_reached", started: 3, ended: 6 },
    { id: 3, op: "Borrow", item: 3, reason: "", started: 4, ended: 5 })
  pure val finalHeld = Set(1, 3)
  var done: Set[int]
  var observed: str

  action start = all { init, done' = Set(), observed' = "" }
  action replay = {
    nondet e = oneOf(events)
    all {
      reason == observed,
      not(e.id.in(done)),
      events.forall(p => p.ended < e.started implies p.id.in(done)),
      if (e.op == "Borrow") borrow(e.item) else giveBack(e.item),
      done' = done.union(Set(e.id)),
      observed' = e.reason,
    }
  }
  action stay = all { held' = held, reason' = reason, done' = done, observed' = observed }
  action step = any { replay, stay }
  val unexplained = not(done.size() == events.size() and reason == observed and held == finalHeld)
}
```

```sh
rm -f explained.itf.json
quint verify observed.qnt --main=observed --init=start --step=step \
  --invariant=unexplained --max-steps=3 --out-itf=explained.itf.json
```

**反例が見つかれば、記録を説明する順序がある。** 求めるのは「説明できない」を破る実行なので、合否と終了コードが普段の検査と逆になる。

| 結果 | 読み方 |
|---|---|
| 終了コードが 1 で、`explained.itf.json` が書かれた | 説明できる。書かれた順序がその一例である |
| 終了コードが 0 で、ファイルが無い | 説明できない。コード、モデル、記録のどれが誤っているかを調べる。操作の少ない実行で記録を取り直すと、原因を絞りやすい |
| 終了コードが 0 以外で、ファイルが無い | 照合できない。決まりの結論には使わず、型の誤りや時間切れを直して、もう一度動かす |

- **`--max-steps` には、記録した操作の数を渡す。** 少ないと、正しい記録も「説明できない」になる。応答に現れない手を持つモデルでは、その手数も足す。
- **成否が分からない操作があるなら、起きた場合と起きなかった場合の両方を許す形に変える。** `Event` に `known: bool` を足し、その操作の `ended` は、ほかのどの番号よりも大きくする。直前に選んだ操作の `known` を `checked` に残し、`reason == observed` を `checked implies reason == observed` に替える。`unexplained` の件数の条件は、`events.forall(e => e.known implies e.id.in(done))` に替える。
- **同時に二つ以上照合するなら、`--server-endpoint` でポートを分ける。** 同じポートを使うと、片方が始まらない。
- **`stay` を消さない。** 消すと、進めなくなった記録がデッドロックの反例として出て、説明できた記録と区別できない。

## 照合そのものを確かめる

**守りを一つ外した実装の記録が、説明できないと判定されることを見る。** 読み取りの直後に止める同期点で割り込みを起こし、操作が重なった件数も数える。開始をそろえるだけでは、守りを外しても違反が起きない実行が多い。一度も重なっていなければ、同時実行を調べたことにならない。

説明できることが示すのは、その一回の実行がモデルと矛盾しないことである。モデルが決まりを読み違えていれば、誤った実行も説明できる。起きなかった順序と、記録していない値は分からない。モデルに無いロック待ちや時間切れは、範囲外として書く。

引き受けるのは、記録する処理と変換の保守、操作の数とともに増える探索の時間である。操作が重ならず、モデルが書き出した操作列で足りる決まりでは、この照合を省いてよい。
