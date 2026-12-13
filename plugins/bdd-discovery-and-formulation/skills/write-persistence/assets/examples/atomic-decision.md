# 研究助成の選考の永続化

選考委員の採択・見送りと評価理由を同時に確定し、申請者へ一組の結果として示せるようにする。[助成選考の業務知識](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md)

## 残す事実と時点

受付判定と採否の確定は別の事実である。選考委員が示す理由と採否は入力条件から求められないため、確定結果に残す。

| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- | --- |
| リソース系 | 業務 | `grant_applications` | 現在状態 | 受付と審査の区別 |
| リソース系 | 業務 | `grant_decisions` | 現在状態 | 採否を決める |

## 論理テーブル

### `grant_applications`

提出された申請と受付の結果。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `application_id` | 識別子 | PK | 申請番号 |
| `round` | 文字列 |  | 募集回 |
| `applicant` | 文字列 |  | 申請者 |
| `screening` | 文字列 |  | 受付前・審査へ進んだ・受付拒否 |
| `plan` | 文字列 |  | 提出時の計画書の有無 |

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

確定済みの受付が審査待ちへ進んだことと、採否がまだないことを判定に使う。選考を委ねられた委員の選択、理由、確定時点が一緒に成立してから委員に受付と申請番号を返す。申請者へはその確定結果と理由を示す。審査待ちからどちらへ移るかは、採否の行から決まる。[状態不変条件1　同じ申請の採否は一つまで](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md)

## 根拠とBDDの対応

| 業務知識のBDD | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md) | BDD-CDM-001 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md) | BDD-CDM-002 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md) | 対象外 |
| [BDD-BK-004](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md) | 対象外 |

受付を拒む二件は受付判定の変更に当たり、ここでは委員の採否の確定だけを扱う。

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

同じ申請の採否を二重に確定できず、採否の一部だけが見える期間がないことを保証する。

## BDD

### [BDD-CDM-001] 採択とその評価理由が一緒に確定する

```gherkin
Given: 林のR-8は2026年7月1日に応募条件を満たして審査待ちになり、採否はまだない。
When: 2026年7月2日 14:00に選考委員の岸が調査の実現性を評価して採択を示す。
Then: 採択と評価理由が確定し、岸に受付とR-8を返す。受付判定と計画書は保つ。
```

#### データの状態

**Before**

**`grant_applications`**

| application_id | round | applicant | screening | plan |
| --- | --- | --- | --- | --- |
| R-8 | 第1回 | 林 | 審査へ進んだ | あり |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan |
| --- | --- | --- | --- | --- |
| R-8 | 第1回 | 林 | 審査へ進んだ | あり |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| **R-8** | **採択** | **調査の実現性を評価** | **2026年7月2日 14:00** |

### [BDD-CDM-002] 見送りも理由を伴う審査の確定結果になる

```gherkin
Given: 林のR-8は2026年7月1日に応募条件を満たして審査待ちになり、採否はまだない。
When: 2026年7月2日 14:00に選考委員の岸が調査の実現性を低く評価して見送りを示す。
Then: 見送りと評価理由が確定し、岸に受付とR-8を返す。受付判定と計画書は保つ。
```

#### データの状態

**Before**

**`grant_applications`**

| application_id | round | applicant | screening | plan |
| --- | --- | --- | --- | --- |
| R-8 | 第1回 | 林 | 審査へ進んだ | あり |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan |
| --- | --- | --- | --- | --- |
| R-8 | 第1回 | 林 | 審査へ進んだ | あり |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| **R-8** | **見送り** | **調査の実現性を低く評価** | **2026年7月2日 14:00** |
