# 部署宛てのお知らせに用いる過去の所属のクエリ

業務領域ID: `DEPARTMENT-TRANSFER`

配布担当者は、当時使えた所属でお知らせの宛先に社員を含めた理由を説明し、訂正後の同じ時点の所属も確かめられる。[所属異動の業務知識](../../../write-business-knowledge/assets/examples/retrospective-correction.md)

## 取得仕様

### 対象時点と把握時点を指定して所属を確認する

社員一人の対象時点の所属を、指定した把握時点までに確定した判断で答える。配布理由の照合では、配布担当者が配布の記録で特定した社員と配布時点を使う。[配布時の所属を照合できる期間と時点](../../../write-business-collaboration/assets/examples/correction-after-handoff.md#配布時の所属を照合できる期間と時点)に従って対象時点と把握時点を指定する。指定された把握時点までの確定を含むと確認できない場合は、所属を返さず確認待ちとする。社員・対象時点・把握時点を特定できない要求や、照合を担う配布担当者または人事担当者と確認できない要求には所属を渡さない。応答の扱いは未決である。

## 読み取り元と実現可否

配布記録の社員番号と transfer_decisions の employee を照合し、この見本の異動番号M-7で対象を特定する。recorded_at が把握時点以下の決定から sequence が最大の一件を選び、その effective_at と対象時点を比べる。発効時点より前は from_department、発効時点以降は to_department を返す。この見本の対象は異動M-7の前後に限る。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `transfer_decisions` | [永続化の定義](../../../write-persistence/assets/examples/effective-and-recorded-time.md) |

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 配布担当の配布記録 | お知らせ番号、宛先部署、配布時点、配布先の社員番号 | 範囲の外: [業務連携の責任の境界](../../../write-business-collaboration/assets/examples/correction-after-handoff.md#責任の境界) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-DEPARTMENT-TRANSFER-002](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | BDD-DEPARTMENT-TRANSFER-009 |
| [BDD-DEPARTMENT-TRANSFER-003](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | BDD-DEPARTMENT-TRANSFER-010 |
| [BDD-DEPARTMENT-TRANSFER-004](../../../write-business-collaboration/assets/examples/correction-after-handoff.md) | BDD-DEPARTMENT-TRANSFER-009 |
| [BDD-DEPARTMENT-TRANSFER-005](../../../write-business-collaboration/assets/examples/correction-after-handoff.md) | BDD-DEPARTMENT-TRANSFER-010 |
| [配布を説明できる保存の保証](../../../write-persistence/assets/examples/effective-and-recorded-time.md#業務制約-説明期間にある配布の所属を復元できる) | BDD-DEPARTMENT-TRANSFER-009、BDD-DEPARTMENT-TRANSFER-010 |

## 照合・決定待ち

要照合。指定された把握時点までの人事の確定を読み取れたことを確かめる根拠を確認する。

未決。社員や時点を特定できない要求や、照合を担う担当者と確認できない要求への応答は、クエリの担当者が決める。

未決。説明期間を過ぎたクエリ、期間内に受けた照合の回答が期間を過ぎる場合、根拠を復元できない過去の配布で返す内容は、[業務連携の照合・決定待ち](../../../write-business-collaboration/assets/examples/correction-after-handoff.md#照合決定待ち)に従う。

## 物理設計への申し送り

対象時点に対する判断を、指定した把握時点までの確定順で再現できることを保証する。

## BDD

### [BDD-DEPARTMENT-TRANSFER-009] 配布担当が当時知っていた所属を返す

```gherkin
Given: 2026年7月2日 09:00、配布担当者が総務部宛てのお知らせAを佐藤に配布した。
And: 7月5日に異動M-7の発効時点が訂正された。
And: クエリ側は佐藤（E-12）の配布記録を読めている。
And: クエリ側は9月30日23:59までの人事の確定を読めている。
When: 木村が2026年9月30日 23:59に、対象時点と把握時点をともに2026年7月2日 09:00として佐藤の所属の取得を求める。
Then: 当初の判断ではまだ発効していないため、総務部を返す。
And: 配布担当者はAの宛先に佐藤を含めた根拠を確認できる。
```

#### データの状態

**Before**

**所与: 配布担当の配布記録**

| お知らせ番号 | 宛先部署 | 配布時点 | 配布先の社員番号 |
| --- | --- | --- | --- |
| A | 総務部 | 2026年7月2日 09:00 | E-12 |

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| M-7 | 2 | E-12 | 総務部 | 調達部 | 2026年7月1日 09:00 | 2026年7月5日 10:00 |

**取得結果**

| 所属 |
| --- |
| 総務部 |

### [BDD-DEPARTMENT-TRANSFER-010] 訂正後の知識で同じ対象時点を答える

```gherkin
Given: 2026年7月2日 09:00、配布担当者が総務部宛てのお知らせAを佐藤に配布した。
And: 7月5日に異動M-7の発効時点が訂正された。
And: クエリ側は佐藤（E-12）の配布記録を読めている。
And: クエリ側は9月30日23:59までの人事の確定を読めている。
When: 木村が2026年9月30日 23:59に、対象時点を2026年7月2日 09:00、把握時点をクエリの時点として佐藤の所属の取得を求める。
Then: 訂正後の発効時点を過ぎているため、調達部を返す。
```

#### データの状態

**Before**

**所与: 配布担当の配布記録**

| お知らせ番号 | 宛先部署 | 配布時点 | 配布先の社員番号 |
| --- | --- | --- | --- |
| A | 総務部 | 2026年7月2日 09:00 | E-12 |

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| M-7 | 2 | E-12 | 総務部 | 調達部 | 2026年7月1日 09:00 | 2026年7月5日 10:00 |

**取得結果**

| 所属 |
| --- |
| 調達部 |
