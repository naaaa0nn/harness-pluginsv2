# 倉庫の出荷と集荷の永続化

業務領域ID: `PICKUP-DISPATCH`

倉庫担当者が中断の後も元の番号で結果を確かめられるよう、運送会社へ依頼を送る前に明細を確定する。
初回の応答の記録と、その時点で倉庫側に確定している結果を区別する。

約束は [明細ごとの引渡しと残りの確認](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#明細ごとの引渡しと残りの確認) が持つ。

## 残す事実と時点

倉庫・予定日・運送会社で、集荷予定を特定する。
予定を実施すると、全明細の番号と依頼内容を残し、初回の応答を記録するまでは各明細の初回結果を `未記録` とする。

初回の応答で結果が示されなかった明細は、初回結果を `未確認` と記録する。
これで、初回の応答そのものを記録できなかった明細と区別できる。
どちらも現在結果が `未確認` なら、結果を確かめる対象になる。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `pickup_lines` | 現在状態 | 同じ予定の再実施防止、元の明細の確認、初回結果の保持 |

## 論理テーブル

### `pickup_lines`

一行は、倉庫側で確定した一明細である。
運送会社の中で、明細番号が一意になる。

`initial_result` と `current_result` の値は[集荷依頼の業務知識の状態](../../../write-business-knowledge/assets/examples/batch-dispatch.md#状態)から来る。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `warehouse` | text | 不可 |  | 倉庫 |
| `pickup_on` | date | 不可 |  | 予定日 |
| `carrier` | text | 不可 | PK | 運送会社 |
| `line_id` | text | 不可 | PK | 運送会社への元の明細番号 |
| `parcel` | text | 不可 |  | 荷物 |
| `initial_result` | text | 不可 |  | 初回の応答の結果。値：`unrecorded`（未記録）、`accepted`（受付）、`refused`（拒否）、`unconfirmed`（未確認） |
| `current_result` | text | 不可 |  | その時点で倉庫側に確定している結果。値：`accepted`（受付）、`refused`（拒否）、`unconfirmed`（未確認） |

## 保存の保証

#### 業務制約: 同じ集荷予定の実施は一回まで

予定の実施は、倉庫・予定日・運送会社が一致する明細がすでにあるかで判定する。
成立すれば、初回結果が未記録、現在結果が未確認の全明細を一緒に確定し、予定を識別する組を返す（BDD-PICKUP-DISPATCH-015、BDD-PICKUP-DISPATCH-016）。
明細がすでにあれば、それを理由に拒み、予定を識別する組を返す（BDD-PICKUP-DISPATCH-014）。

送信に進めるのは、明細を確定した後である。
問い合わせに進むには、確定した明細の `carrier` と `line_id` があれば足りる。

明細の確定直後の停止と、運送会社の受領後に応答を失った場合で、倉庫の記録は同じになりうる。
この記録からは、送信や受領の有無は導けない。

[状態不変条件1　同じ集荷予定の実施は一回まで](../../../write-business-knowledge/assets/examples/batch-dispatch.md#状態不変条件1同じ集荷予定の実施は一回まで)を、これらの BDD で確かめる。

#### 業務制約: 実施時の結果は後から変わらない

初回の一括応答の記録は、全明細の初回結果を一緒に確定する（BDD-PICKUP-DISPATCH-012）。
受付か拒否が示された未確認の明細では、現在結果も一緒に確定する。
確定回答が示されなかった明細は、初回結果を `未確認` とし、現在結果を保つ。
[初回の応答を記録する](../../../write-business-knowledge/assets/examples/batch-dispatch.md#初回の応答を記録する)と、[状態不変条件2　実施時の結果は後から変わらない](../../../write-business-knowledge/assets/examples/batch-dispatch.md#状態不変条件2実施時の結果は後から変わらない)を指す。

後日の回答の記録は、現在結果が `未確認` の明細に、運送会社がその明細について保証した確定回答を使う。
運送会社と明細番号が一致する受付か拒否を確かめられれば、現在結果を確定して明細番号を返す（BDD-PICKUP-DISPATCH-013、BDD-PICKUP-DISPATCH-017）。
適用できる確定回答が無ければ、それを理由に記録を拒み、対象を未確認のまま保つ（BDD-PICKUP-DISPATCH-018）。
[明細の確定回答を記録する](../../../write-business-knowledge/assets/examples/batch-dispatch.md#明細の確定回答を記録する)を指す。

後日の回答を記録しても、初回結果の `未記録` や `未確認` は保つ。

### 操作が重なったとき

重なった実施・記録の結果は、どれかの順に一つずつ確定した結果と同じにする。
確定していない明細と結果は、ほかの実施・記録の判定に使わない。

業務知識は要求の順を約束していないので、どちらが先に確定するかは約束しない。

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
| --- | --- | --- |
| 同じ予定の明細がまだ無いこと | 確定の時点の明細で判定し直す | BDD-PICKUP-DISPATCH-019 |
| 明細の現在結果が未確認であること | 確定の時点の現在結果で判定し直す | BDD-PICKUP-DISPATCH-020 |

どちらも判定し直すのは、実施が一回までであることと、確定した結果が一件であることが、今ある明細についての決まりだからである。
同じ確定回答の記録が重なったとき、後の一件に返す結果は未決である（照合・決定待ち）。

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 出荷担当者が決めた対象荷物 | 倉庫・予定日・運送会社で特定した予定の対象荷物 | 範囲の外: [他の業務に委ねること](../../../write-business-knowledge/assets/examples/batch-dispatch.md#他の業務に委ねること) |
| 運送会社の確定回答 | 運送会社と元の明細番号ごとに保証された受付・拒否 | 範囲の外: [回答を適用する明細](../../../write-business-collaboration/assets/examples/response-identity.md#回答を適用する明細) |

実施には、出荷担当者がその予定の対象と決めた荷物の集合が要る。
対象荷物を確かめられない間は、明細を確定できない。

記録の根拠は、運送会社が応答で確定した結果と、その結果が効く明細である。
クエリが返す結果は倉庫担当者が確かめるためのもので、記録の判定には使わない。

## 照合・決定待ち

未決。
明細の確定をもって、安全に送信を再開できるか。
運送会社の約束に依存する（[確認結果が不明なときの送信再開](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#確認結果が不明なときの送信再開)）。

未決。
訂正された回答を、どの時点から有効とするか。
決まったら、説明と記録に要る事実を確かめる（[訂正された回答の効力](../../../write-business-collaboration/assets/examples/response-identity.md#訂正された回答の効力)）。

未決。
初回の応答や同じ確定回答の記録を重ねて求めた倉庫担当者に返す結果と、明細の確定に使う対象荷物の確認時点。
対象荷物を確かめられないときに、実施を拒むか保留するか。
[業務知識の照合・決定待ち](../../../write-business-knowledge/assets/examples/batch-dispatch.md#照合決定待ち)に従う。

## 物理設計への申し送り

- 一括応答の記録が、全明細を一緒に確定するか、何も残さないこと
- [操作が重なったとき](#操作が重なったとき)の表のとおりの結果になること

## BDD

### [BDD-PICKUP-DISPATCH-012] 一括応答から明細ごとの初回結果が確定する

```gherkin
Given: 東倉庫は2026年6月1日16:00に運送会社XへA、B、Cの集荷を依頼した
And: Xは初回の応答でM-101の受付を確定回答として示した
And: Xは初回の応答でM-102の拒否を確定回答として示した
And: Xは初回の応答でM-103について確定回答を示していない
When: 倉庫担当者がその初回の応答を記録する
Then: 3明細の初回結果がそれぞれ受付、拒否、未確認として一緒に確定する
And: Aの現在結果は受付である
And: Bの現在結果は拒否である
And: Cの現在結果は未確認である
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

**所与: 運送会社の確定回答**

| 運送会社 | 明細番号 | 確定回答 |
| --- | --- | --- |
| X | M-101 | 受付 |
| X | M-102 | 拒否 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | **accepted** | **accepted** |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | **refused** | **refused** |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | **unconfirmed** | unconfirmed |

### [BDD-PICKUP-DISPATCH-013] 受領後に失った応答を元の明細の確認から補う

```gherkin
Given: 運送会社Xが東倉庫の2026年6月1日分を受領した
And: Xは初回の応答を失った
And: 2026年6月2日分のM-104の依頼がある
And: Xは16:10の応答でM-103の受付を確定回答として示した
When: 倉庫担当者がその受付を記録する
Then: 前日分のCの現在結果を受付として確定する
And: 倉庫担当者にM-103を返す
And: 初回結果の未記録は保たれる
And: 前日分のA、Bの事実は保たれる
And: 翌日分のDの事実は保たれる
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月2日 | X | M-104 | D | unrecorded | unconfirmed |

**所与: 運送会社の確定回答**

| 運送会社 | 明細番号 | 確定回答 |
| --- | --- | --- |
| X | M-103 | 受付 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | **accepted** |
| 東倉庫 | 2026年6月2日 | X | M-104 | D | unrecorded | unconfirmed |

### [BDD-PICKUP-DISPATCH-014] 未確認の明細があっても同じ予定を再実施しない

```gherkin
Given: 出荷担当者が東倉庫の2026年6月1日分の対象荷物に決めたA、B、Cを確認できる
And: この予定の明細は確定済みである
And: 運送会社Xからの受付は倉庫に記録されていない
And: 運送会社Xからの拒否は倉庫に記録されていない
When: 2026年6月2日16:00に倉庫担当者が同じ6月1日分の実施を求める
Then: 同じ予定の明細がすでに確定していることを理由に、再実施を拒む
And: 予定を識別する組を返す
And: 明細を追加しない
And: 確定済みの明細は保たれる
NOTE: Rule: [状態不変条件1　同じ集荷予定の実施は一回まで](../../../write-business-knowledge/assets/examples/batch-dispatch.md#状態不変条件1同じ集荷予定の実施は一回まで)
Reason: 当該予定の明細がすでに確定している
```


#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

**所与: 出荷担当者が決めた対象荷物**

| 倉庫 | 予定日 | 運送会社 | 対象荷物 |
| --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | A、B、C |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

### [BDD-PICKUP-DISPATCH-015] 翌日の予定の実施で前日の未確認の明細を変えない

```gherkin
Given: 東倉庫から運送会社Xへの2026年6月1日分のM-103は未確認である
And: 出荷担当者は2026年6月2日分の対象荷物をDの一件と決めている
And: 倉庫担当者はそれを確認できる
And: この予定の荷物Dの明細番号にはM-104を使う
When: 2026年6月2日16:00に倉庫担当者が当日分の実施を求める
Then: Dの明細M-104が確定する
And: 倉庫担当者に当日分の予定を識別する組を返す
And: 前日分のM-103は保たれる
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

**所与: 出荷担当者が決めた対象荷物**

| 倉庫 | 予定日 | 運送会社 | 対象荷物 |
| --- | --- | --- | --- |
| 東倉庫 | 2026年6月2日 | X | D |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |
| **東倉庫** | **2026年6月2日** | **X** | **M-104** | **D** | **unrecorded** | **unconfirmed** |

### [BDD-PICKUP-DISPATCH-016] 送信前の停止に備えて元の明細を全件確定する

```gherkin
Given: 出荷担当者は東倉庫から運送会社Xへの2026年6月1日分の対象荷物をA、B、Cと決めている
And: 倉庫担当者はそれを確認できる
And: 明細は未確定である
And: この予定の明細番号としてM-101、M-102、M-103を使う
When: 2026年6月1日16:00に倉庫担当者が当日分の実施を求める
Then: 明細が全件一緒に確定する
And: 倉庫担当者に予定を識別する組を返す
And: この直後、送信前に停止しても、元のM-103は未確認の明細として残る
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |  |  |

**所与: 出荷担当者が決めた対象荷物**

| 倉庫 | 予定日 | 運送会社 | 対象荷物 |
| --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | A、B、C |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| **東倉庫** | **2026年6月1日** | **X** | **M-101** | **A** | **unrecorded** | **unconfirmed** |
| **東倉庫** | **2026年6月1日** | **X** | **M-102** | **B** | **unrecorded** | **unconfirmed** |
| **東倉庫** | **2026年6月1日** | **X** | **M-103** | **C** | **unrecorded** | **unconfirmed** |

### [BDD-PICKUP-DISPATCH-017] 後日の明示的な拒否を現在結果に確定する

```gherkin
Given: 東倉庫の2026年6月1日分の初回の応答は失われた
And: 運送会社Xは2026年6月2日の応答でM-103の明示的な拒否を確定回答として示した
When: 倉庫担当者がその拒否を記録する
Then: Cの現在結果を拒否として確定する
And: 倉庫担当者にM-103を返す
And: 初回結果の未記録は保たれる
And: A、Bの事実は保たれる
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

**所与: 運送会社の確定回答**

| 運送会社 | 明細番号 | 確定回答 |
| --- | --- | --- |
| X | M-103 | 拒否 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | **refused** |

### [BDD-PICKUP-DISPATCH-018] 別明細への回答では記録要求を拒む

```gherkin
Given: 東倉庫の2026年6月1日分は初回の応答を失った
And: M-103は未確認である
And: 2026年6月2日の運送会社Xの応答にはM-101の受付だけがある
When: 倉庫担当者がM-101の受付をM-103に記録するよう求める
Then: 対象明細に適用できる確定回答が無いことを理由に、記録要求を拒む
And: M-103の初回結果と現在結果は保たれる
And: 他の明細は保たれる
NOTE: Rule: [明細の確定回答を記録する](../../../write-business-knowledge/assets/examples/batch-dispatch.md#明細の確定回答を記録する)
Reason: M-101への受付はM-103に適用できない
```


#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

**所与: 運送会社の確定回答**

| 運送会社 | 明細番号 | 確定回答 |
| --- | --- | --- |
| X | M-101 | 受付 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

### [BDD-PICKUP-DISPATCH-019] 同じ予定の実施が重なれば、先に確定した一方だけが明細を確定する

```gherkin
Given: 出荷担当者が東倉庫の2026年6月1日分の対象荷物に決めたA、B、Cを確認できる
And: 同じ6月1日分の実施の要求を、二つ受け付けた
And: 一方の実施が、2026年6月1日 16:00にM-101、M-102、M-103の明細として先に確定した
When: もう一方の実施を確定する
Then: 同じ予定の明細がすでに確定していることを理由に、後の実施を拒む
And: 予定を識別する組を返す
And: 先に確定した3明細を保ち、明細を追加しない
NOTE: Rule: [状態不変条件1　同じ集荷予定の実施は一回まで](../../../write-business-knowledge/assets/examples/batch-dispatch.md#状態不変条件1同じ集荷予定の実施は一回まで)
Reason: 確定の時点で、6月1日分の明細がすでにある
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

**所与: 出荷担当者が決めた対象荷物**

| 倉庫 | 予定日 | 運送会社 | 対象荷物 |
| --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | A、B、C |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | unconfirmed |

### [BDD-PICKUP-DISPATCH-020] 同じ確定回答の記録が重なっても、現在結果は一件のまま保たれる

```gherkin
Given: 東倉庫の2026年6月1日分は初回の応答を失った
And: 運送会社XはM-103の受付を確定回答として示した
And: その受付を記録する要求を、二つ受け付けた
And: 一方の記録が、M-103の現在結果を受付として先に確定した
When: もう一方の記録を確定する
Then: M-103の現在結果は受付のまま保たれる
And: M-103の初回結果の未記録は保たれる
And: 他の明細は保たれる
```

後の一件に返す結果は、照合・決定待ちの未決に従う。

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | accepted |

**所与: 運送会社の確定回答**

| 運送会社 | 明細番号 | 確定回答 |
| --- | --- | --- |
| X | M-103 | 受付 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | unrecorded | unconfirmed |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | unrecorded | accepted |
