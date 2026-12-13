# 倉庫の出荷と集荷の永続化

倉庫担当者は一括の集荷依頼を一回だけ実施し、止まっても未確認の明細を見つけて運送会社に確かめられる。[集荷の業務知識](../../../write-business-knowledge/assets/examples/batch-dispatch.md)

## 残す事実と時点

実施した集荷予定を倉庫・集荷日・運送会社の組で特定する。各明細について、運送会社に照会する明細番号、初回結果、最新の確認結果を残す。初回の応答が届くまでの「応答待ち」と、その応答に明細がなかった「未確認」を区別する。

| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- | --- |
| リソース系 | 業務 | `pickup_lines` | 現在状態 | 同じ予定の再実施防止と実施時の結果の保持 |

## 論理テーブル

### `pickup_lines`

一行は一括依頼に含まれた荷物の一明細。明細番号は運送会社の中で一意である。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `warehouse` | 文字列 |  | 倉庫 |
| `pickup_on` | 日付 |  | 予定日 |
| `carrier` | 識別子 | PK | 運送会社 |
| `line_id` | 識別子 | PK | 運送会社への明細番号 |
| `parcel` | 文字列 |  | 荷物 |
| `initial_result` | 文字列 |  | 応答待ち・受付・拒否・未確認 |
| `current_result` | 文字列 |  | 受付・拒否・未確認 |

## 保存の保証

#### 業務制約: 同じ集荷予定の実施は一回まで

実施要求は、確定済みの明細に同じ集荷予定があるかで判定する。初回の実施時は予定にある明細番号と依頼内容を全件一緒に確定してから運送会社に送る。既に実施した予定への新しい実施要求は拒み、予定を識別する組と理由を返す。送信に失敗して受付の有無が分からない場合は、必ず元の明細番号で運送会社に確認して続きの判断を行う。[状態不変条件1　同じ集荷予定の実施は一回まで](../../../write-business-knowledge/assets/examples/batch-dispatch.md)

#### 業務制約: 実施時の結果は後から変わらない

初回応答を確定するとき、応答にない明細の初回結果は未確認になる。後日の確認では、明細番号が一致する行の現在結果だけを確定する。倉庫担当者へは結果を記録した明細番号を返す。[状態不変条件2　実施時の結果は後から変わらない](../../../write-business-knowledge/assets/examples/batch-dispatch.md)

## 根拠とBDDの対応

| 業務知識のBDD | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/batch-dispatch.md) | BDD-CDM-001 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/batch-dispatch.md) | BDD-CDM-002 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/batch-dispatch.md) | BDD-CDM-003 |
| [BDD-BK-004](../../../write-business-knowledge/assets/examples/batch-dispatch.md) | BDD-CDM-004 |

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

確定した依頼の送信を再開できるようにする。送信後に応答が失われても、元の明細番号で受付を確認できる保証を運送会社との契約に照らす。

## BDD

### [BDD-CDM-001] 一括応答から明細ごとの初回結果が確定する

```gherkin
Given: 東倉庫は2026年6月1日 16:00に運送会社XへA、B、Cを一括で依頼し、確定した明細は応答待ちである。
When: XがAの受付とBの拒否だけを初回の応答として返す。
Then: Aの受付、Bの拒否、Cの未確認が初回結果として確定する。
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 応答待ち | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 応答待ち | 未確認 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 応答待ち | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | **受付** | **受付** |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | **拒否** | **拒否** |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | **未確認** | 未確認 |

### [BDD-CDM-002] 中断後は未確認だった明細だけを確かめる

```gherkin
Given: 東倉庫の2026年6月1日分でCは初回未確認だった。倉庫担当者は2026年6月2日にM-103をXに照会した。
When: XからM-103の受付が確認できたので、その応答を記録する。
Then: Cの現在結果が受付として確定する。担当者にM-103を返す。初回結果とA、Bの事実は保つ。
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 受付 | 受付 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 拒否 | 拒否 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未確認 | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 受付 | 受付 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 拒否 | 拒否 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未確認 | **受付** |

### [BDD-CDM-003] 未確認の明細があっても同じ予定を再実施しない

```gherkin
Given: 東倉庫の2026年6月1日分はXへ実施済みで、Cは未確認である。
When: 2026年6月2日 16:00に倉庫担当者が同じ2026年6月1日分を実施しようとする。
Then: 再実施を拒否し、明細を追加しない。
NOTE: Rule: 同じ集荷予定の実施は一回まで
Reason: 当該予定の明細が既に確定している。
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 受付 | 受付 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 拒否 | 拒否 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未確認 | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 受付 | 受付 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 拒否 | 拒否 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未確認 | 未確認 |

### [BDD-CDM-004] 次の予定は明細を確定し別の一括依頼として続けられる

```gherkin
Given: 東倉庫の2026年6月1日分はCが未確認である。2026年6月2日のXへの予定にはDがある。
When: 2026年6月2日 16:00に倉庫担当者が当日分を実施する。
Then: Dの明細が確定し、当日分の予定を識別する組を返す。前日分のCは保つ。
```

#### データの状態

**Before**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 受付 | 受付 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 拒否 | 拒否 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未確認 | 未確認 |

**After**

**`pickup_lines`**

| warehouse | pickup_on | carrier | line_id | parcel | initial_result | current_result |
| --- | --- | --- | --- | --- | --- | --- |
| 東倉庫 | 2026年6月1日 | X | M-101 | A | 受付 | 受付 |
| 東倉庫 | 2026年6月1日 | X | M-102 | B | 拒否 | 拒否 |
| 東倉庫 | 2026年6月1日 | X | M-103 | C | 未確認 | 未確認 |
| **東倉庫** | **2026年6月2日** | **X** | **M-104** | **D** | **応答待ち** | **未確認** |
