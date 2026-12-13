# 研究助成の選考結果の照会

事務局は募集回ごとに確定した採否を照合し、途中で新しい採否が確定しても、一回の点検で対象を飛ばさない。[助成選考の業務知識](../../../write-business-knowledge/assets/examples/discretion-and-overlapping-rejections.md)

## 取得仕様

### 確定した採否を分けて取得する

この見本の点検契約では、一件は指定の募集回で採否が確定した一申請とする。事務局が取得する順は採否の確定時刻、同時刻なら申請番号の昇順である。一回の点検の開始時点までの確定結果を一件ずつ読み、後から確定した結果は次回の点検の対象とする。開始時点までの事実を確認できない間は結果を返さず再確認を促す。

## 読み取り元と実現可否

grant_applications の round で募集回を絞り、application_id で grant_decisions を結合する。decided_at が点検開始時点以下の確定済みの採否を選ぶ。二回目以降は直前の結果の確定時刻と申請番号の組より後を読む。順位は点検の順であり、採否を決める評価には使わない。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `grant_applications` | [永続化の定義](../../../write-persistence/assets/examples/atomic-decision.md) |
| `grant_decisions` | [永続化の定義](../../../write-persistence/assets/examples/atomic-decision.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-CDM-001](../../../write-persistence/assets/examples/atomic-decision.md) | BDD-QDM-001、BDD-QDM-002 |
| [BDD-CDM-002](../../../write-persistence/assets/examples/atomic-decision.md) | BDD-QDM-001、BDD-QDM-002 |

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

点検のすべての取得で同じ開始時点までの確定結果を参照できるようにする。

## BDD

### [BDD-QDM-001] 確定が同時刻でも申請番号で取得順が決まる

```gherkin
Given: 第1回にR-8とR-9の採否が2026年7月2日 14:00に確定した。事務局は2026年7月2日 14:30に点検を始め、一件ずつ取得する。
When: 事務局が点検の一件目を照会する。
Then: R-8を返す。R-9は同時刻だが、次の取得の対象として残る。続きありと返す。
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

### [BDD-QDM-002] 途中で確定が増えても点検開始時の同順位の残りだけを返す

```gherkin
Given: 2026年7月2日 14:30開始の点検でR-8まで取得済みである。開始後にR-11の採否が2026年7月2日 15:00に確定した。
When: 事務局が同じ点検の続きを一件照会する。
Then: 同じ14:00に確定したR-9を返し、この点検の対象は残っていないと示す。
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
