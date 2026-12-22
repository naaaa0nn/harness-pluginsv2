# 研究助成の選考結果の照会

業務領域ID: `RESEARCH-GRANT-SELECTION`

事務局は募集回ごとに確定した採否を照合し、途中で新しい採否が確定しても、一回の点検で対象を飛ばさない。本人に説明する場面では、事務局は対象の申請の結果と理由を一組で確認する。[助成選考の業務知識](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md)

## 取得仕様

### 確定した採否を分けて取得する

この見本の点検契約では、一件は指定の募集回で採否が確定した一申請とする。事務局が取得する順は採否の確定時刻、同時刻なら申請番号の昇順である。一回の点検の開始時点までの確定結果を一件ずつ読み、後から確定した結果は次回の点検の対象とする。開始時点までの事実を確認できない間は結果を返さず再確認を促す。

### 本人に説明する申請の結果を確かめる

事務局が申請者本人へ説明するため、申請番号と申請者番号の組で対象を指定する。対象を特定できない要求や事務局の担当者と確認できない要求への応答は未決であり、申請の結果は渡さない。

照会時点までに必要な確定を読めていれば、確定した採否と評価理由、または受付拒否とその理由を一組で返す。受付前・受付保留・審査待ちで採否が未確定なら「採否未確定」を返す。必要な確定まで読めたと確認できない場合は「確認待ち」を返す。[BDD-RESEARCH-GRANT-SELECTION-009](../../../write-use-case/assets/examples/result-received-by-applicant.md)、[BDD-RESEARCH-GRANT-SELECTION-011](../../../write-use-case/assets/examples/result-received-by-applicant.md)

## 読み取り元と実現可否

grant_applications の round で募集回を絞り、application_id で grant_decisions を結合する。decided_at が点検開始時点以下の確定済みの採否を選ぶ。二回目以降は直前の結果の確定時刻と申請番号の組より後を読む。順位は点検の順であり、採否を決める評価には使わない。

説明用の取得は application_id と applicant で対象を確かめ、同じ application_id の採否と reason を読む。受付の状態と拒否理由は screening と screening_reasons を読む。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `grant_applications` | [永続化の定義](../../../write-persistence/assets/examples/atomic-decision.md) |
| `grant_decisions` | [永続化の定義](../../../write-persistence/assets/examples/atomic-decision.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-RESEARCH-GRANT-SELECTION-012](../../../write-persistence/assets/examples/atomic-decision.md) | BDD-RESEARCH-GRANT-SELECTION-016、BDD-RESEARCH-GRANT-SELECTION-017、BDD-RESEARCH-GRANT-SELECTION-018 |
| [BDD-RESEARCH-GRANT-SELECTION-014](../../../write-persistence/assets/examples/atomic-decision.md) | BDD-RESEARCH-GRANT-SELECTION-019 |
| [BDD-RESEARCH-GRANT-SELECTION-009](../../../write-use-case/assets/examples/result-received-by-applicant.md) | BDD-RESEARCH-GRANT-SELECTION-018 |
| [BDD-RESEARCH-GRANT-SELECTION-011](../../../write-use-case/assets/examples/result-received-by-applicant.md) | BDD-RESEARCH-GRANT-SELECTION-019 |
| [採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#採否を決める) | BDD-RESEARCH-GRANT-SELECTION-020 |
| [本人に説明する申請の結果を確かめる](#本人に説明する申請の結果を確かめる) | BDD-RESEARCH-GRANT-SELECTION-021 |
| [BDD-RESEARCH-GRANT-SELECTION-013](../../../write-persistence/assets/examples/atomic-decision.md) | BDD-RESEARCH-GRANT-SELECTION-016、BDD-RESEARCH-GRANT-SELECTION-017 |

## 照合・決定待ち

要照合。点検の開始時点や説明用の照会時点までの確定を読み取れたことを、どの根拠で確認できるかを確かめる。

未決。対象を特定できない要求や事務局の担当者と確認できない要求への応答は、照会の担当者が決める。

未決。この照会の結果から、申請者本人に届いたかは分からない。不達時に本人がどこで確かめ直せるかは[業務連携](../../../write-business-collaboration/assets/examples/transfer-of-authority.md#照合決定待ち)で決める。

## 物理設計への申し送り

点検のすべての取得で同じ開始時点までの確定結果を参照できるようにする。

## BDD

### [BDD-RESEARCH-GRANT-SELECTION-016] 確定が同時刻でも申請番号で取得順が決まる

```gherkin
Given: 第1回にR-8の採否が2026年7月2日 14:00に確定した。
And: 第1回にR-9の採否が2026年7月2日 14:00に確定した。
And: 事務局は2026年7月2日 14:30に点検を始め、一件ずつ取得する。
And: 照会側は点検開始時点までの確定を読めている。
When: 事務局が点検の一件目を照会する。
Then: R-8を返す。
And: R-9は同時刻だが、次の取得の対象として残る。
And: 続きありと返す。
```

#### データの状態

**Before**

**`grant_applications`**

| application_id | round |
| --- | --- |
| R-9 | 第1回 |
| R-8 | 第1回 |

**`grant_decisions`**

| application_id | outcome | decided_at |
| --- | --- | --- |
| R-9 | 見送り | 2026年7月2日 14:00 |
| R-8 | 採択 | 2026年7月2日 14:00 |

**取得結果**

| 申請番号 | 採否 | 点検の残り |
| --- | --- | --- |
| R-8 | 採択 | あり |

### [BDD-RESEARCH-GRANT-SELECTION-017] 途中で確定が増えても点検開始時の同順位の残りだけを返す

```gherkin
Given: 2026年7月2日 14:30開始の点検でR-8まで取得済みである。
And: 開始後にR-11の採否が2026年7月2日 15:00に確定した。
And: 照会側は点検開始時点までの確定を読めている。
When: 事務局が同じ点検の続きを一件照会する。
Then: 同じ14:00に確定したR-9を返す。
And: この点検の対象は残っていないと示す。
```

#### データの状態

**Before**

**`grant_applications`**

| application_id | round |
| --- | --- |
| R-11 | 第1回 |
| R-8 | 第1回 |
| R-9 | 第1回 |

**`grant_decisions`**

| application_id | outcome | decided_at |
| --- | --- | --- |
| R-11 | 採択 | 2026年7月2日 15:00 |
| R-8 | 採択 | 2026年7月2日 14:00 |
| R-9 | 見送り | 2026年7月2日 14:00 |

**取得結果**

| 申請番号 | 採否 | 点検の残り |
| --- | --- | --- |
| R-9 | 見送り | なし |

### [BDD-RESEARCH-GRANT-SELECTION-018] 採択の説明に使う結果と評価理由を同じ申請から取得する

```gherkin
Given: 林（U-08）のR-8は2026年7月2日 14:00に採択が確定した。
And: 林（U-08）のR-8は2026年7月2日 14:00に「調査の実現性を評価」が確定した。
And: 照会側は同日14:30までの確定を読めている。
When: 事務局が林本人への説明に使うR-8の結果を同日 14:30に申請番号R-8と申請者番号U-08で照会する。
Then: R-8の採択と評価理由を一組で返す。
```

#### データの状態

**Before**

**`grant_applications`**

| application_id | applicant | screening | screening_reasons |
| --- | --- | --- | --- |
| R-8 | U-08 | 審査待ち | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| R-8 | 採択 | 調査の実現性を評価 | 2026年7月2日 14:00 |

**取得結果**

| 申請番号 | 結果 | 理由 |
| --- | --- | --- |
| R-8 | 採択 | 調査の実現性を評価 |

### [BDD-RESEARCH-GRANT-SELECTION-019] 受付拒否は審査による見送りと区別できる

```gherkin
Given: 林（U-08）のR-8は「計画書なし」で受付を拒まれた。
And: R-8の採否は確定していない。
And: 照会側は照会時点までの確定を読めている。
When: 事務局が林本人への説明に使うR-8の結果を申請番号R-8と申請者番号U-08で照会する。
Then: R-8の受付拒否を返す。
And: 「計画書なし」を返す。
```

#### データの状態

**Before**

**`grant_applications`**

| application_id | applicant | screening | screening_reasons |
| --- | --- | --- | --- |
| R-8 | U-08 | 受付拒否 | [計画書なし] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**取得結果**

| 申請番号 | 結果 | 理由 |
| --- | --- | --- |
| R-8 | 受付拒否 | 計画書なし |

### [BDD-RESEARCH-GRANT-SELECTION-020] 照会時点まで読めて採否がなければ採否未確定

```gherkin
Given: 照会側は2026年7月2日14:30までの確定を読めている。
And: 林（U-08）のR-8は審査待ちである。
And: R-8の採否はない。
When: 事務局が2026年7月2日14:30に、林本人への説明に使う結果を申請番号R-8と申請者番号U-08で照会する。
Then: R-8の採否は未確定と返す。
```

#### データの状態

**Before**

**`grant_applications`**

| application_id | applicant | screening | screening_reasons |
| --- | --- | --- | --- |
| R-8 | U-08 | 審査待ち | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**取得結果**

| 申請番号 | 確認結果 |
| --- | --- |
| R-8 | 採否未確定 |

### [BDD-RESEARCH-GRANT-SELECTION-021] 照会時点までの採否を読めたか分からなければ確認待ち

```gherkin
Given: 林（U-08）のR-8の審査待ちは読めている。
And: 照会側で読めた確定は2026年7月2日13:59までである。
And: 14:00に確定した採択と評価理由は、まだ読めていない。
When: 事務局が2026年7月2日14:30に、林本人への説明に使う結果を申請番号R-8と申請者番号U-08で照会する。
Then: 確認待ちと返す。
```

#### データの状態

**Before**

**`grant_applications`**

| application_id | applicant | screening | screening_reasons |
| --- | --- | --- | --- |
| R-8 | U-08 | 審査待ち | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**取得結果**

| 申請番号 | 確認結果 |
| --- | --- |
| R-8 | 確認待ち |
