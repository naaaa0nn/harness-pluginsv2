# 講座の予約の照会

申込者は、受付中の開催回に申し込むかを決めるために空席数を確認できる。[講座予約の業務知識](../../../write-business-knowledge/assets/examples/concurrent-reservation.md)

## 取得仕様

### 開催回の空席を確認する

開催回一件について、取得時に確認できた同一時点の定員と成立済み予約数から空席数と空席区分を返す。この見本では結果の基準時点を添え、照会時点から1分以内の事実なら利用できる。1分を超える場合や確認できない場合は確認待ちを返す。申込みの成否は、その後のコマンドの判定時点に決まる。

## 読み取り元と実現可否

courses の capacity から、course_reservations の course_id が一致する reservation_id の件数を引く。ほかの開催回の予約や未確定の申込は数えない。空席区分は[業務知識の導出](../../../write-business-knowledge/assets/examples/concurrent-reservation.md#開催回の空席区分)に従う。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `courses` | [永続化の定義](../../../write-persistence/assets/examples/concurrent-capacity.md) |
| `course_reservations` | [永続化の定義](../../../write-persistence/assets/examples/concurrent-capacity.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-CDM-001](../../../write-persistence/assets/examples/concurrent-capacity.md) | BDD-QDM-001、BDD-QDM-002 |

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

定員と確定した予約の集合が同じ時点を指し、その時点を結果に添えられるようにする。

## BDD

### [BDD-QDM-001] 最後の一席が残っている時点では一席と答える

```gherkin
Given: 2026年6月1日 10:00時点でK-17は定員10席で9件が成立済みである。K-18にも一件がある。
When: 申込者が2026年6月1日 10:01にK-17の空席を照会する。
Then: 2026年6月1日 10:00時点の空席1席と「空席あり」を返す。
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |
| K-18 | 2 |

**`course_reservations`**

| reservation_id | course_id |
| --- | --- |
| R-1 | K-17 |
| R-2 | K-17 |
| R-3 | K-17 |
| R-4 | K-17 |
| R-5 | K-17 |
| R-6 | K-17 |
| R-7 | K-17 |
| R-8 | K-17 |
| R-9 | K-17 |
| R-20 | K-18 |

**取得結果**

| 開催回 | 空席数 | 区分 | 基準時点 |
| --- | --- | --- | --- |
| K-17 | 1 | 空席あり | 2026年6月1日 10:00 |

### [BDD-QDM-002] 同じ開催回の予約が一件増えると満席になる

```gherkin
Given: 2026年6月1日 10:01時点で定員10席のK-17に田中の予約も成立し、合計10件である。K-18にも一件がある。
When: 申込者が2026年6月1日 10:01にK-17の空席を照会する。
Then: 2026年6月1日 10:01時点の空席0席と「満席」を返す。
```

#### データの状態

**Before**

**`courses`**

| course_id | capacity |
| --- | --- |
| K-17 | 10 |
| K-18 | 2 |

**`course_reservations`**

| reservation_id | course_id |
| --- | --- |
| R-1 | K-17 |
| R-2 | K-17 |
| R-3 | K-17 |
| R-4 | K-17 |
| R-5 | K-17 |
| R-6 | K-17 |
| R-7 | K-17 |
| R-8 | K-17 |
| R-9 | K-17 |
| R-10 | K-17 |
| R-20 | K-18 |

**取得結果**

| 開催回 | 空席数 | 区分 | 基準時点 |
| --- | --- | --- | --- |
| K-17 | 0 | 満席 | 2026年6月1日 10:01 |
