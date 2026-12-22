# 研究助成の選考の永続化

業務領域ID: `RESEARCH-GRANT-SELECTION`

選考委員の採択・見送りと評価理由を同時に確定する。
申請者には、採否と理由を一組の結果として示せる。

決まりは [助成選考の業務知識](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md) が持つ。

## 残す事実と時点

受付判定と採否の確定は、別の事実である。
選考委員が示す採否と理由は入力から求められないので、確定した結果として残す。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `grant_applications` | 現在状態 | 受付と審査の区別 |
| 業務 | `grant_decisions` | 現在状態 | 採否を決める |

この資料は、委員による採否の確定を扱う。
受付の状態と受付拒否の理由は、保存済みの事実として読む。
受付保留からの再判定は、[受付保留の遷移制約](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#遷移制約)に従う。

## 論理テーブル

### `grant_applications`

一行は、提出された申請と受付の結果である。

`screening` の値は[助成申請の業務知識の状態](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#状態)から来る。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `application_id` | text | 不可 | PK | 申請番号 |
| `round` | text | 不可 |  | 募集回 |
| `applicant` | text | 不可 |  | 申請者番号 |
| `screening` | text | 不可 |  | 受付の判定。値：`pending`（受付前）、`on_hold`（受付保留）、`in_review`（審査待ち）、`rejected`（受付拒否） |
| `plan` | boolean | 不可 |  | 提出時に計画書があるか |
| `screening_reasons` | text[] | 不可 |  | 受付拒否の理由の一覧。受付拒否以外は空の一覧 |

### `grant_decisions`

一行は、選考委員が確定した採否と評価理由である。
採否は一申請につき一行までである。

`outcome` の値は[採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#採否を決める)で選考委員が選ぶ採否から来る。

| 列 | 型 | NULL | キー | 意味 |
| --- | --- | --- | --- | --- |
| `application_id` | text | 不可 | PK、FK | 申請番号 |
| `outcome` | text | 不可 |  | 採否。値：`adopted`（採択）、`declined`（見送り） |
| `reason` | text | 不可 |  | 選考委員が示した評価の理由 |
| `decided_at` | timestamptz | 不可 |  | 採否が確定した時点 |

| 関係元 | 関係先 | 多重度 | 意味 |
| --- | --- | --- | --- |
| `grant_applications` | `grant_decisions` | 1対0か1 | 申請に対して委員が確定した採否 |

申請は、採否を持たないか、一つだけ持つ。

```mermaid
erDiagram
    grant_applications ||--o| grant_decisions : "申請に対して委員が確定した採否"
    grant_applications {
        text application_id PK "申請番号"
        text round "募集回"
        text applicant "申請者番号"
        text screening "受付の判定"
        boolean plan "提出時に計画書があるか"
        text[] screening_reasons "受付拒否の理由の一覧。受付拒否以外は空の一覧"
    }
    grant_decisions {
        text application_id PK, FK "申請番号"
        text outcome "採否"
        text reason "選考委員が示した評価の理由"
        timestamptz decided_at "採否が確定した時点"
    }
```

## 保存の保証

#### 業務制約: 同じ申請の採否は一つまで

判定には、確定した受付が審査待ちであることと、採否がまだ無いことを使う。
成立すれば、委員の選択、理由、確定の時点を一緒に確定し、委員に受付と申請番号を返す（BDD-RESEARCH-GRANT-SELECTION-012、BDD-RESEARCH-GRANT-SELECTION-013）。
受付判定は保たれ、審査の結果は採否の行から分かる。

審査待ちでない申請には、採否を確定しない（BDD-RESEARCH-GRANT-SELECTION-014）。

採否の確定の前に止まれば、結果の行は残らない。
確定の後に結果の説明が中断しても、事務局は同じ申請番号の確定した組を使える。

[状態不変条件1　同じ申請の採否は一つまで](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#状態不変条件1同じ申請の採否は一つまで)を、これらの BDD で確かめる。

### 操作が重なったとき

重なった採否の確定の結果は、どれかの順に一つずつ確定した結果と同じにする。
確定していない採否と理由は、ほかの確定の判定に使わず、一部だけが見えることもない。

業務知識は委員の間の順を約束していないので、どちらの委員の採否が先に確定するかは約束しない。

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
| --- | --- | --- |
| 同じ申請の採否がまだ無いこと | 確定の時点の採否で判定し直す | BDD-RESEARCH-GRANT-SELECTION-015 |

判定し直すのは、採否が一つまでであることが、同じ申請の行どうしの決まりだからである。

### 所与の読み取り元

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 選考の委任 | その募集回の申請の採否を決める委員 | 範囲の外: [採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#採否を決める) |

採否の確定の時点に、その募集回について効力のある委任を確かめる。
委任を確かめられないときの扱いは、[採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#採否を決める)に従う。

## 照合・決定待ち

未決。
確定した結果を申請者本人へ届ける経路と、届かないときの担い手。
[業務連携](../../../write-business-collaboration/assets/examples/transfer-of-authority.md#照合決定待ち)で決める。
この資料の採否の行からは、本人が結果を受け取ったかは分からない。

要照合。
委員にその募集回の選考が委ねられたことを、事務局のどの記録で確かめられるか。

## 物理設計への申し送り

- 採否、理由、確定の時点を一緒に確定するか、何も残さないこと
- [操作が重なったとき](#操作が重なったとき)の表のとおりの結果になること

## BDD

各場面で申請者番号 `U-08` が林を指す。

### [BDD-RESEARCH-GRANT-SELECTION-012] 採択とその評価理由が一緒に確定する

```gherkin
Given: 林のR-8は2026年7月1日に応募条件を満たして審査待ちになった
And: R-8の採否はまだない
When: 2026年7月2日 14:00に選考委員の岸が調査の実現性を評価して採択を示す
Then: 採択が確定する
And: 評価理由が確定する
And: 岸に受付とR-8を返す
And: 受付判定は保たれる
And: 計画書は保たれる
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
| R-8 | 第1回 | U-08 | in_review | true | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | in_review | true | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| **R-8** | **adopted** | **調査の実現性を評価** | **2026年7月2日 14:00** |

### [BDD-RESEARCH-GRANT-SELECTION-013] 見送りも理由を伴う審査の確定結果になる

```gherkin
Given: 林のR-8は2026年7月1日に応募条件を満たして審査待ちになった
And: R-8の採否はまだない
When: 2026年7月2日 14:00に選考委員の岸が調査の実現性を低く評価して見送りを示す
Then: 見送りが確定する
And: 評価理由が確定する
And: 岸に受付とR-8を返す
And: 受付判定は保たれる
And: 計画書は保たれる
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
| R-8 | 第1回 | U-08 | in_review | true | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | in_review | true | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| **R-8** | **declined** | **調査の実現性が低い** | **2026年7月2日 14:00** |

### [BDD-RESEARCH-GRANT-SELECTION-014] 受付を拒んだ申請に採否を確定しない

```gherkin
Given: 林のR-8は2026年7月1日に「計画書なし」で受付を拒まれた
And: R-8の採否はない
When: 2026年7月2日 14:00に選考委員の岸がR-8の見送りを示す
Then: 審査待ちでないことを理由に、採否の確定を拒む
And: R-8の受付拒否は保たれる
And: R-8の受付拒否の理由は保たれる
NOTE: Rule: [採否を決める](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#採否を決める)
Reason: R-8は審査待ちに進んでいない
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
| R-8 | 第1回 | U-08 | rejected | false | [計画書なし] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | rejected | false | [計画書なし] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| （行なし） |  |  |  |

### [BDD-RESEARCH-GRANT-SELECTION-015] 二人の委員の採否が重なれば、先に確定した一方だけが成立する

```gherkin
Given: 林のR-8は2026年7月1日に応募条件を満たして審査待ちになった
And: 第1回の選考を委ねられた岸と森が、R-8の採否をそれぞれ示した
And: 岸の採択と評価理由が、2026年7月2日 14:00に先に確定した
When: 森の見送りを確定する
Then: R-8の採否がすでにあることを理由に、森の見送りを拒む
And: 岸の採択と評価理由を保つ
NOTE: Rule: [状態不変条件1　同じ申請の採否は一つまで](../../../write-business-knowledge/assets/examples/discretion-and-multiple-rejections.md#状態不変条件1同じ申請の採否は一つまで)
Reason: 確定の時点で、R-8には岸の採択が確定している
```

#### データの状態

**Before**

**所与: 選考の委任**

| 募集回 | 委員 | 委任を確認した時点 |
| --- | --- | --- |
| 第1回 | 森 | 2026年7月2日 14:01 |

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | in_review | true | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| R-8 | adopted | 調査の実現性を評価 | 2026年7月2日 14:00 |

**After**

**`grant_applications`**

| application_id | round | applicant | screening | plan | screening_reasons |
| --- | --- | --- | --- | --- | --- |
| R-8 | 第1回 | U-08 | in_review | true | [] |

**`grant_decisions`**

| application_id | outcome | reason | decided_at |
| --- | --- | --- | --- |
| R-8 | adopted | 調査の実現性を評価 | 2026年7月2日 14:00 |
