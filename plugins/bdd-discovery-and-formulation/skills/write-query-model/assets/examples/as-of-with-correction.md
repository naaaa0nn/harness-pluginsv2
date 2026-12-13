# 部署宛てのお知らせに用いる過去の所属の照会

人事担当者は配布当時に知り得た所属と、訂正後に分かった同じ時点の所属の両方を説明できる。[所属異動の業務知識](../../../write-business-knowledge/assets/examples/retrospective-correction.md)

## 取得仕様

### 対象時点と把握時点を指定して所属を確認する

社員一人の対象時点の所属を、指定した把握時点までに確定した判断で答える。把握時点に照会時点を指定できる。指定された把握時点までの確定を含むと確認できない場合は、所属を返さず確認待ちとする。

## 読み取り元と実現可否

transfer_decisions の employee と transfer_id で対象を特定する。recorded_at が把握時点以下の決定から sequence が最大の一件を選び、その effective_at と対象時点を比べる。発効時点より前は from_department、発効時点以降は to_department を返す。この見本の対象は異動M-7の前後に限る。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `transfer_decisions` | [永続化の定義](../../../write-persistence/assets/examples/effective-and-recorded-time.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | BDD-QDM-001 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | BDD-QDM-002 |

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

対象時点に対する判断を、指定した把握時点までの確定順で再現できることを保証する。

## BDD

### [BDD-QDM-001] 配布担当が当時知っていた所属を返す

```gherkin
Given: 2026年7月2日 09:00にお知らせを配布した後、2026年7月5日に異動M-7の発効日が訂正された。
When: 木村が2026年7月6日 10:00に、対象時点と把握時点をともに2026年7月2日 09:00として佐藤の所属を照会する。
Then: 当初の判断ではまだ発効していないため、総務部を返す。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| M-7 | 2 | 佐藤 | 総務部 | 調達部 | 2026年7月1日 09:00 | 2026年7月5日 10:00 |

**取得結果**

| 所属 |
| --- |
| 総務部 |

### [BDD-QDM-002] 訂正後の知識で同じ対象時点を答える

```gherkin
Given: 2026年7月2日 09:00にお知らせを配布した後、2026年7月5日に異動M-7の発効日が訂正された。
When: 木村が2026年7月6日 10:00に、対象時点を2026年7月2日 09:00、把握時点を照会時点として佐藤の所属を照会する。
Then: 訂正後の発効時点を過ぎているため、調達部を返す。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| M-7 | 2 | 佐藤 | 総務部 | 調達部 | 2026年7月1日 09:00 | 2026年7月5日 10:00 |

**取得結果**

| 所属 |
| --- |
| 調達部 |
