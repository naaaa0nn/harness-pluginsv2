# 図書館の貸出のクエリ

業務領域ID: `LIBRARY-LOAN`

利用者は自分が返す本と返却期限を確認し、期限の早い本から準備できる。[貸出の業務知識](../../../write-business-knowledge/assets/examples/entity-lifecycle.md)

## 取得仕様

### 返却する本を確認する

この見本の取得契約では、一件は本人の未返却貸出一件とする。窓口での確認時点で貸出済みの本を対象とし、延滞中も含める。返却期限の昇順、同じ期限なら貸出時刻の昇順で本の番号と期限を返す。期限と貸出時刻がともに同じ本の間では順序を保証しない。確認時点までの確定を確認できない場合は確認待ちを返し、再確認を促す。この取得契約の適用範囲は本人を利用者番号で特定できる場合とする。対象を特定できない要求や本人と確認できない要求への応答は未決であり、貸出一覧を返さない。

## 読み取り元と実現可否

loans の borrower で絞り、loan_id で loan_events を結ぶ。返却の有無は同じ loan_id の出来事で判定する。確認時点までに貸出があり返却がない貸出を選ぶ。book_id と due_on を返し、貸出の occurred_at を同期限の順序に使う。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `loans` | [永続化の定義](../../../write-persistence/assets/examples/event-history.md) |
| `loan_events` | [永続化の定義](../../../write-persistence/assets/examples/event-history.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-LIBRARY-LOAN-001](../../../write-business-knowledge/assets/examples/entity-lifecycle.md) | BDD-LIBRARY-LOAN-018 |
| [BDD-LIBRARY-LOAN-002](../../../write-business-knowledge/assets/examples/entity-lifecycle.md) | BDD-LIBRARY-LOAN-017 |
| [BDD-LIBRARY-LOAN-004](../../../write-business-knowledge/assets/examples/entity-lifecycle.md) | BDD-LIBRARY-LOAN-018、BDD-LIBRARY-LOAN-019 |
| [BDD-LIBRARY-LOAN-014](../../../write-persistence/assets/examples/event-history.md) | BDD-LIBRARY-LOAN-018、BDD-LIBRARY-LOAN-019 |
| [BDD-LIBRARY-LOAN-010](../../../write-use-case/assets/examples/read-to-decide.md) | BDD-LIBRARY-LOAN-019 |
| [BDD-LIBRARY-LOAN-011](../../../write-use-case/assets/examples/read-to-decide.md) | BDD-LIBRARY-LOAN-018 |
| [返す本を確かめるときの未達と回復](../../../write-use-case/assets/examples/read-to-decide.md#未達と回復) | BDD-LIBRARY-LOAN-020 |

## 照合・決定待ち

要照合。窓口の確定をどの時点まで `loans` と `loan_events` の両方から読めたかを、読み取り元がどの根拠で示せるかを確かめる。

未決。利用者番号で本人を特定できない場合の応答は、クエリの担当者が決める。

## 物理設計への申し送り

同じ確認時点で貸出と返却をそろえた結果を返す。

## BDD

### [BDD-LIBRARY-LOAN-017] 延滞中も含め、同じ期限なら先に借りた本を先に返す

```gherkin
Given: 田中（U-12）はB-17を借りている。
And: 田中（U-12）はB-20を借りている。
And: 田中（U-12）はB-21を借りている。
And: クエリ側は2026年6月16日 10:00までの確定を読めている。
And: どの貸出にも返却はない。
When: 田中が2026年6月16日 10:00に返す本の確認を求める。
Then: B-17、B-20、B-21の順に期限を返す。
And: 貸出の事実は保たれる。
```

#### データの状態

**Before**

**`loans`**

| loan_id | book_id | borrower | due_on |
| --- | --- | --- | --- |
| L-104 | B-21 | U-12 | 2026年6月16日 |
| L-103 | B-20 | U-12 | 2026年6月16日 |
| L-101 | B-17 | U-12 | 2026年6月15日 |

**`loan_events`**

| loan_id | kind | occurred_at |
| --- | --- | --- |
| L-104 | 貸出 | 2026年6月2日 11:00 |
| L-103 | 貸出 | 2026年6月2日 09:00 |
| L-101 | 貸出 | 2026年6月1日 10:00 |

**取得結果**

| 本の番号 | 返却期限 |
| --- | --- |
| B-17 | 2026年6月15日 |
| B-20 | 2026年6月16日 |
| B-21 | 2026年6月16日 |

### [BDD-LIBRARY-LOAN-018] 同じ本を二回借りていても返却済みだけなら0件

```gherkin
Given: 田中（U-12）はB-17のL-101を2026年6月15日 10:00に返した。
And: 田中（U-12）はB-17を借り直したL-102を2026年6月21日 10:00に返した。
And: クエリ側は6月21日 11:00までの確定を読めている。
When: 田中が2026年6月21日 11:00に返す本の確認を求める。
Then: 返却する本は0件である。
```

#### データの状態

**Before**

**`loans`**

| loan_id | book_id | borrower | due_on |
| --- | --- | --- | --- |
| L-101 | B-17 | U-12 | 2026年6月15日 |
| L-102 | B-17 | U-12 | 2026年7月4日 |

**`loan_events`**

| loan_id | kind | occurred_at |
| --- | --- | --- |
| L-101 | 貸出 | 2026年6月1日 10:00 |
| L-101 | 返却 | 2026年6月15日 10:00 |
| L-102 | 貸出 | 2026年6月20日 10:00 |
| L-102 | 返却 | 2026年6月21日 10:00 |

**取得結果**

| 本の番号 | 返却期限 |
| --- | --- |
| （行なし） |  |

### [BDD-LIBRARY-LOAN-019] 前の返却を除き、借り直した本は返す対象に含める

```gherkin
Given: 田中（U-12）はB-17の貸出L-101を2026年6月15日 10:00に返した。
And: 田中（U-12）は6月20日 10:00にL-102でB-17を借り直した。
And: クエリ側は6月20日 11:00までの確定を読めている。
When: 田中が6月20日 11:00に返す本の確認を求める。
Then: L-102に対応するB-17と期限を一件返す。
And: L-101の返却は保たれる。
```

#### データの状態

**Before**

**`loans`**

| loan_id | book_id | borrower | due_on |
| --- | --- | --- | --- |
| L-101 | B-17 | U-12 | 2026年6月15日 |
| L-102 | B-17 | U-12 | 2026年7月4日 |

**`loan_events`**

| loan_id | kind | occurred_at |
| --- | --- | --- |
| L-101 | 貸出 | 2026年6月1日 10:00 |
| L-101 | 返却 | 2026年6月15日 10:00 |
| L-102 | 貸出 | 2026年6月20日 10:00 |

**取得結果**

| 本の番号 | 返却期限 |
| --- | --- |
| B-17 | 2026年7月4日 |

### [BDD-LIBRARY-LOAN-020] 読めた範囲が古ければ返却の要否を保留する

```gherkin
Given: 窓口はL-102の返却を2026年6月21日 10:00に確定した。
And: クエリ側で読めた確定は同日 09:59までである。
And: L-102の返却はクエリ側でまだ読めていない。
When: 田中（U-12）が6月21日 11:00に返す本の確認を求める。
Then: 確認待ちを返す。
And: 再確認を促す。
```

#### データの状態

**Before**

**`loans`**

| loan_id | book_id | borrower | due_on |
| --- | --- | --- | --- |
| L-101 | B-17 | U-12 | 2026年6月15日 |
| L-102 | B-17 | U-12 | 2026年7月4日 |

**`loan_events`**

| loan_id | kind | occurred_at |
| --- | --- | --- |
| L-101 | 貸出 | 2026年6月1日 10:00 |
| L-101 | 返却 | 2026年6月15日 10:00 |
| L-102 | 貸出 | 2026年6月20日 10:00 |

**取得結果**

| 確認結果 |
| --- |
| 確認待ち |
