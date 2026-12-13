# 部署宛てのお知らせに用いる所属異動の永続化

人事は異動の発効時点を訂正しても、当初確定した判断を後から説明できるようにする。[所属異動の業務知識](../../../write-business-knowledge/assets/examples/retrospective-correction.md)

## 残す事実と時点

異動の発効時点と、その判断を確定した時点を別々に残す。訂正は同じ異動の次の判断として追加する。過去の判断から有効期間の始まりと終わりを再構成できる。

| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- | --- |
| イベント系 | 業務 | `transfer_decisions` | イベント列 | 発効時点の訂正と当時の所属の説明 |

## 論理テーブル

### `transfer_decisions`

一行は異動の最初の判断か、発効時点を訂正した後の判断を表す。異動番号と判断順の組で一意になる。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `transfer_id` | 識別子 | PK | 異動番号 |
| `sequence` | 整数 | PK | 同じ異動の判断順 |
| `employee` | 文字列 |  | 社員 |
| `from_department` | 文字列 |  | 異動元 |
| `to_department` | 文字列 |  | 異動先 |
| `effective_at` | 日時 |  | 所属が切り替わる時点 |
| `recorded_at` | 日時 |  | この判断を確定した時点 |

## 保存の保証

#### 業務制約: 所属の説明に使う判断の順序は一意である

訂正は確定済みの同じ異動を対象にする。判定で読んだ異動に対し、前の判断を保ったまま新しい発効時点・判断順・確定時点を一緒に追加し、異動番号を返す。[状態不変条件1　所属の説明に使う判断の順序は一意である](../../../write-business-knowledge/assets/examples/retrospective-correction.md)

## 根拠とBDDの対応

| 業務知識のBDD | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | BDD-CDM-001、BDD-CDM-002 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | クエリデータモデル |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | クエリデータモデル |

所属の説明に用いる二つの BDD は、確定済みの判断を使う[照会の見本](../../../write-query-model/assets/examples/as-of-with-correction.md)で確かめる。

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

同じ異動の訂正が競合しても、確定順が一意になることと以前の判断が上書きされないことを保証する。

## BDD

### [BDD-CDM-001] 遡及訂正でも元の判断を残す

```gherkin
Given: 木村は2026年6月29日 10:00に、M-7で佐藤が総務部から調達部へ2026年7月3日 09:00に移ると確定した。
When: 木村が2026年7月5日 10:00に発効時点を2026年7月1日 09:00へ訂正する。
Then: 新しい判断が確定し、M-7を返す。当初の判断は保たれる。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**After**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| **M-7** | **2** | **佐藤** | **総務部** | **調達部** | **2026年7月1日 09:00** | **2026年7月5日 10:00** |

### [BDD-CDM-002] 再訂正の後にも一度目の訂正を説明できる

```gherkin
Given: M-7には当初の判断と、2026年7月5日 10:00に確定した発効時点の訂正がある。
When: 木村が2026年7月6日 10:00に発効時点を2026年7月2日 09:00へ再訂正する。
Then: 三件目の判断が確定し、M-7を返す。当初と一度目の訂正は保たれる。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| M-7 | 2 | 佐藤 | 総務部 | 調達部 | 2026年7月1日 09:00 | 2026年7月5日 10:00 |

**After**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| M-7 | 2 | 佐藤 | 総務部 | 調達部 | 2026年7月1日 09:00 | 2026年7月5日 10:00 |
| **M-7** | **3** | **佐藤** | **総務部** | **調達部** | **2026年7月2日 09:00** | **2026年7月6日 10:00** |
