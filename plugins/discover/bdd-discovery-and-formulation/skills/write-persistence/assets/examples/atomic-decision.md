# 研究助成の選考の永続化

選考委員の採択・見送りと評価理由を同時に確定し、申請者へ一組の結果として示せるようにする。[助成選考の業務知識](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md)

## 残す事実と時点

受付判定と採否の確定は別の事実である。選考委員が示す理由と採否は入力条件から求められないため、確定結果に残す。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `grant_applications` | 現在状態 | 受付と審査の区別 |
| 業務 | `grant_decisions` | 現在状態 | 採否を決める |

## 論理テーブル

### `grant_applications`

提出された申請と受付の結果。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `application_id` | 識別子 | PK | 申請番号 |
| `round` | 文字列 |  | 募集回 |
| `applicant` | 識別子 |  | 申請者番号 |
| `screening` | 文字列 |  | 受付前・受付保留・審査待ち・受付拒否 |
| `plan` | 文字列 |  | 提出時の計画書の有無 |
| `screening_reasons` | 順序付き文字列の一覧 |  | 受付拒否の理由。受付拒否以外は空 |

### `grant_decisions`

選考委員が確定した採否と評価理由。採否の記録は一申請につき一行まで。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `application_id` | 識別子 | PK、FK | 申請番号 |
| `outcome` | 文字列 |  | 採択・見送り |
| `reason` | 文字列 |  | 選考委員が示した評価の理由 |
| `decided_at` | 日時 |  | 採否が確定した時点 |

| 関係元 | 関係先 | 多重度 | 意味 |
| --- | --- | --- | --- |
| `grant_applications` | `grant_decisions` | 1対0か1 | 申請に対して委員が確定した採否 |

## 保存の保証

#### 業務制約: 同じ申請の採否は一つまで

確定済みの受付が審査待ちであることと、採否がまだないことを判定に使う。選考を委ねられた委員の選択、理由、確定時点を一緒に確定してから委員に受付と申請番号を返す。受付判定は保たれ、申請の審査結果は採否の行から分かる。採否の確定前に止まれば結果の行はなく、確定後に結果の説明が中断しても事務局は同じ申請番号の確定済みの組を使える。[状態不変条件1　同じ申請の採否は一つまで](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md)

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 選考の委任 | その募集回の申請の採否を決める委員 | 範囲の外: [採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md#採否を決める) |

採否の確定時点に、その募集回について効力のある委任を確認する。委任を確認できないときの扱いは[採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md#採否を決める)に従う。

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md) | BDD-CDM-001 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md) | BDD-CDM-002 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md) | 対象外 |
| [採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md#採否を決める) | BDD-CDM-003 |
| [BDD-BK-004](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md) | 対象外 |
| [BDD-BC-001](../../../write-business-collaboration/assets/examples/transfer-of-authority.md) | BDD-CDM-002 |
| [BDD-BC-003](../../../write-business-collaboration/assets/examples/transfer-of-authority.md) | BDD-CDM-001 |

この見本は委員による採否の確定を扱う。受付の状態と受付拒否の理由は、入力となる保存済みの事実を使う。受付保留からの再判定は[受付保留の遷移制約](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md#遷移制約)に従う。

## 照合・決定待ち

未決。確定結果を申請者本人へ届ける経路と、不達時の担い手は[業務連携](../../../write-business-collaboration/assets/examples/transfer-of-authority.md#照合決定待ち)で決める。このモデルの採否の行からは本人が結果を受け取ったか分からない。

要照合。委員にその募集回の選考が委ねられたことを、事務局のどの記録で確認できるかを確かめる。

## 物理設計への申し送り

同じ申請の採否を二重に確定できず、採否の一部だけが見える期間がないことを保証する。

## BDD

各場面で申請者番号 `U-08` が林を指す。

### [BDD-CDM-001] 採択とその評価理由が一緒に確定する

```gherkin
Given: 林のR-8は2026年7月1日に応募条件を満たして審査待ちになった。
And: R-8の採否はまだない。
When: 2026年7月2日 14:00に選考委員の岸が調査の実現性を評価して採択を示す。
Then: 採択が確定する。
And: 評価理由が確定する。
And: 岸に受付とR-8を返す。
And: 受付判定は保たれる。
And: 計画書は保たれる。
```

#### データの状態

**Before**

**所与: 選考の委任**

| 募集回 | 委員 | 委任を確認した時点 |
| --- | --- | --- |
| 第1回 | 岸 | 2026年7月2日 14:00 |

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | 審査待ち | あり | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | 審査待ち | あり | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| **R-8** | **採択** | **調査の実現性を評価** | **2026年7月2日 14:00** |

### [BDD-CDM-002] 見送りも理由を伴う審査の確定結果になる

```gherkin
Given: 林のR-8は2026年7月1日に応募条件を満たして審査待ちになった。
And: R-8の採否はまだない。
When: 2026年7月2日 14:00に選考委員の岸が調査の実現性を低く評価して見送りを示す。
Then: 見送りが確定する。
And: 評価理由が確定する。
And: 岸に受付とR-8を返す。
And: 受付判定は保たれる。
And: 計画書は保たれる。
```

#### データの状態

**Before**

**所与: 選考の委任**

| 募集回 | 委員 | 委任を確認した時点 |
| --- | --- | --- |
| 第1回 | 岸 | 2026年7月2日 14:00 |

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | 審査待ち | あり | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | 審査待ち | あり | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| **R-8** | **見送り** | **調査の実現性が低い** | **2026年7月2日 14:00** |

### [BDD-CDM-003] 受付を拒んだ申請に採否を確定しない

```gherkin
Given: 林のR-8は2026年7月1日に「計画書なし」で受付を拒まれた。
And: R-8の採否はない。
When: 2026年7月2日 14:00に選考委員の岸がR-8の見送りを示す。
Then: 採否の確定を拒む。
And: R-8の受付拒否は保たれる。
And: R-8の受付拒否の理由は保たれる。
NOTE: Rule: [採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md#採否を決める)
Reason: R-8は審査待ちに進んでいない。
```

#### データの状態

**Before**

**所与: 選考の委任**

| 募集回 | 委員 | 委任を確認した時点 |
| --- | --- | --- |
| 第1回 | 岸 | 2026年7月2日 14:00 |

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | 受付拒否 | なし | [計画書なし] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | 受付拒否 | なし | [計画書なし] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |
