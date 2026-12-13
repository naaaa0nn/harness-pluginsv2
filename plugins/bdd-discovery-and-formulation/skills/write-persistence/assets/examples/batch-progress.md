# 倉庫の出荷と集荷の永続化

倉庫担当者が中断後も元の番号で結果を確かめられるよう、運送会社へ依頼を送る前に明細を確定する。初回の応答に関する記録と、その時点で倉庫側に確定している結果を区別する。[明細ごとの引渡しと残りの確認](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#明細ごとの引渡しと残りの確認)

## 残す事実と時点

倉庫・予定日・運送会社で集荷予定を特定する。予定の実施で全明細の番号と依頼内容を残し、初回の応答を記録するまでは各明細の初回結果を `未記録` とする。初回の応答で結果が示されなかった明細を `未確認` と記録すれば、初回の応答自体を記録できなかった明細と区別できる。どちらも現在結果が `未確認` なら結果を確かめる対象になる。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `pickup_lines` | 現在状態 | 同じ予定の再実施防止、元の明細の確認、初回結果の保持 |

## 論理テーブル

### `pickup_lines`

一行は倉庫側で確定した一明細である。運送会社の中で明細番号が一意になる。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `warehouse` | 文字列 |  | 倉庫 |
| `pickup_on` | 日付 |  | 予定日 |
| `carrier` | 識別子 | PK | 運送会社 |
| `line_id` | 識別子 | PK | 運送会社への元の明細番号 |
| `parcel` | 文字列 |  | 荷物 |
| `initial_result` | 文字列 |  | 未記録・受付・拒否・未確認 |
| `current_result` | 文字列 |  | その時点で倉庫側に確定している受付・拒否、または未確認 |

## 保存の保証

#### 業務制約: 同じ集荷予定の実施は一回まで

予定の実施は倉庫・予定日・運送会社が一致する既存の明細の有無で判定する。成立時は、初回結果が未記録、現在結果が未確認の全明細を一緒に確定して、倉庫担当者に予定を識別する組を返す。送信に進めるのは確定後である。明細を確定する要求が競合しても成立は一回までであり、後続の実施要求は予定を識別する組と拒否理由を返す。

照会に進むために必要なのは、確定済みの明細の `carrier` と `line_id` である。明細確定直後の停止と、運送会社の受領後に応答を失った場合で、倉庫の確定済みの記録は同じになりうる。この記録から送信や受領の有無は導けない。[状態不変条件1　同じ集荷予定の実施は一回までを確かめる BDD-BK-003](../../../write-business-knowledge/assets/examples/batch-dispatch.md#bdd-bk-003-同じ予定は重ねて実施しない)・[BDD-BC-004](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#bdd-bc-004-送信前に停止しても元の明細を確認の対象にできる)

#### 業務制約: 実施時の結果は後から変わらない

最初の処理で一括応答を取得できた場合、初回の応答を記録するコマンドは、対応する全明細について初回結果を一緒に確定する。対応する受付または拒否を確認した未確認の明細では、現在結果も同時に確定する。後日の回答を記録するコマンドは、運送会社と明細番号が一致する未確認の明細について現在結果を受付または拒否に確定し、記録した明細番号を倉庫担当者に返す。後日の回答を記録しても、初回結果の `未記録` や `未確認` は保つ。同じ回答が再度届いても確定済みの結果は一件のままである。[明細の確定回答を記録する](../../../write-business-knowledge/assets/examples/batch-dispatch.md#明細の確定回答を記録する)・[BDD-BC-003](../../../write-business-collaboration/assets/examples/response-identity.md#bdd-bc-003-同じ明細の受付が重ねて届いても受付を増やさない)

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 運送会社の確認結果 | 応答に含まれる元の明細番号ごとの受付または拒否 | 範囲の外: [回答を適用する明細](../../../write-business-collaboration/assets/examples/response-identity.md#回答を適用する明細) |

記録コマンドは、運送会社がその応答で示した対象明細の確定回答を使う。確定時に運送会社と番号が対象に一致するかを照合し、確認できなければその明細の受付・拒否の確定を保留する。初回応答で明細が省かれていた場合は、初回結果として `未確認` を記録する。先に確定した結果と食い違う回答の扱いは訂正の合意を待つ。

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [BDD-BC-001](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#bdd-bc-001-一括の回答から明細ごとの受付と拒否が分かる) | BDD-CDM-001 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/batch-dispatch.md#bdd-bk-002-応答を失った荷物は後で受付を記録すると引き渡せる) | BDD-CDM-002 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/batch-dispatch.md#bdd-bk-003-同じ予定は重ねて実施しない) | BDD-CDM-003 |
| [BDD-BK-004](../../../write-business-knowledge/assets/examples/batch-dispatch.md#bdd-bk-004-前日分が未確認でも次の予定は実施できる) | BDD-CDM-004 |
| [BDD-BC-004](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#bdd-bc-004-送信前に停止しても元の明細を確認の対象にできる) | BDD-CDM-005 |
| [BDD-UJ-004](../../../write-use-case/assets/examples/unknown-result.md#bdd-uj-004-同じ明細の拒否が分かれば確認を終えられる) | BDD-CDM-006 |

## 照合・決定待ち

未決。明細の確定をもって安全に送信を再開できるかは、運送会社の約束に依存する。訂正された回答をどの時点から有効とするかが決まったら、説明と記録に必要な事実を確かめる。[確認結果が不明なときの送信再開](../../../write-business-collaboration/assets/examples/partial-fulfillment.md#確認結果が不明なときの送信再開)・[訂正された回答の効力](../../../write-business-collaboration/assets/examples/response-identity.md#訂正された回答の効力)

## 物理設計への申し送り

同じ予定に対する実施要求が競合しても、明細が一組だけ確定するようにする。一括応答を確定する途中で止まっても、一部の変更だけが残らないようにする。

## BDD

### [BDD-CDM-001] 一括応答から明細ごとの初回結果が確定する

```gherkin
Given: 東倉庫は2026年6月1日16:00に運送会社XへA、B、Cの集荷を依頼し、M-101の受付とM-102の拒否だけを含む初回の応答を得た
When: 倉庫担当者がその初回の応答を記録する
Then: 3明細の初回結果がそれぞれ受付、拒否、未確認として一緒に確定する。Aの現在結果は受付、Bは拒否、Cは未確認となる
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | **受付** | **受付** |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | **拒否** | **拒否** |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | **未確認** | 未確認 |

### [BDD-CDM-002] 受領後に失った応答を元の明細の確認から補う

```gherkin
Given: 運送会社Xが東倉庫の2026年6月1日分を受領した後、初回の応答を失った。2026年6月2日分のM-104の依頼後、倉庫担当者は16:10の照会でM-103の受付を確認した
When: 倉庫担当者がその受付を記録する
Then: 前日分のCの現在結果を受付として確定し、倉庫担当者にM-103を返す。初回結果の未記録とA、B、翌日分のDの事実は保つ
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | 未確認 |
| 東倉庫 | 2026年6月2日 | X | M-104 | D | 未記録 | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | **受付** |
| 東倉庫 | 2026年6月2日 | X | M-104 | D | 未記録 | 未確認 |

### [BDD-CDM-003] 未確認の明細があっても同じ予定を再実施しない

```gherkin
Given: 東倉庫の2026年6月1日分の明細は確定済みで、運送会社Xからの受付も拒否も倉庫に記録されていない
When: 2026年6月2日16:00に倉庫担当者が同じ6月1日分の実施を求める
Then: 再実施を拒否し、予定を識別する組と拒否理由を返す。明細を追加せず、確定済みの明細を保つ
  NOTE: Rule: 同じ集荷予定の実施は一回まで（下記のBDD-BK-003）
    Reason: 当該予定の明細がすでに確定している
```

[BDD-BK-003](../../../write-business-knowledge/assets/examples/batch-dispatch.md#bdd-bk-003-同じ予定は重ねて実施しない)

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | 未確認 |

### [BDD-CDM-004] 翌日の予定の実施で前日の未確認の明細を変えない

```gherkin
Given: 東倉庫から運送会社Xへの2026年6月1日分のM-103は未確認である。2026年6月2日分の対象荷物はDの一件である
When: 2026年6月2日16:00に倉庫担当者が当日分の実施を求める
Then: Dの明細M-104が確定し、倉庫担当者に当日分の予定を識別する組を返す。前日分のM-103は保たれる
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | 未確認 |
| **東倉庫** | **2026年6月2日** | **X** | **M-104** | **D** | **未記録** | **未確認** |

### [BDD-CDM-005] 送信前の停止に備えて元の明細を全件確定する

```gherkin
Given: 東倉庫から運送会社Xへの2026年6月1日分の対象荷物はA、B、Cで、まだ明細を確定していない。この予定の明細番号としてM-101、M-102、M-103を使う
When: 2026年6月1日16:00に倉庫担当者が当日分の実施を求める
Then: 明細が全件一緒に確定し、倉庫担当者に予定を識別する組を返す。この直後、送信前に停止しても、元のM-103は未確認の明細として残る
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| （行なし） |  |  |  |  |  |  |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| **東倉庫** | **2026年6月1日** | **X** | **M-101** | **A** | **未記録** | **未確認** |
| **東倉庫** | **2026年6月1日** | **X** | **M-102** | **B** | **未記録** | **未確認** |
| **東倉庫** | **2026年6月1日** | **X** | **M-103** | **C** | **未記録** | **未確認** |

### [BDD-CDM-006] 後日の明示的な拒否を現在結果に確定する

```gherkin
Given: 東倉庫の2026年6月1日分の初回の応答は失われた。倉庫担当者は2026年6月2日の照会で運送会社XからM-103の明示的な拒否を確認した
When: 倉庫担当者がその拒否を記録する
Then: Cの現在結果を拒否として確定し、倉庫担当者にM-103を返す。初回結果の未記録とA、Bの事実は保つ
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 未記録 | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未記録 | **拒否** |
