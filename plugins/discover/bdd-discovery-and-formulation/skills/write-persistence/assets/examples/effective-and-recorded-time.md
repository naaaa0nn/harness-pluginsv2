# 部署宛てのお知らせに用いる所属異動の永続化

人事は異動の発効時点を訂正しても、当初確定した判断を後から説明できるようにする。[所属異動の業務知識](../../../write-business-knowledge/assets/examples/retrospective-correction.md)

## 残す事実と時点

異動の発効時点と、その判断を確定した時点を別々に残す。訂正は同じ異動の次の判断として追加する。過去の判断から有効期間の始まりと終わりを再構成できる。

| 性質 | 論理テーブル | 保存表現 | 根拠 |
| --- | --- | --- | --- |
| 業務 | `transfer_decisions` | イベント列 | 発効時点の訂正と当時の所属の説明 |

## 論理テーブル

### `transfer_decisions`

一行は異動の最初の判断か、発効時点を訂正した後の判断を表す。異動番号と判断順の組で一意になる。

| 列 | 型 | キー | 意味 |
| --- | --- | --- | --- |
| `transfer_id` | 識別子 | PK | 異動番号 |
| `sequence` | 整数 | PK | 同じ異動の判断順 |
| `employee` | 識別子 |  | 人事が社員を特定する社員番号 |
| `from_department` | 文字列 |  | 異動元 |
| `to_department` | 文字列 |  | 異動先 |
| `effective_at` | 日時 |  | 所属が切り替わる時点 |
| `recorded_at` | 日時 |  | この判断を確定した時点 |

## 保存の保証

#### 業務制約: 同じ異動の判断の順は一意である

訂正は確定済みの同じ異動を対象にする。判定で読んだ異動に対し、前の判断を保ったまま新しい発効時点・判断順・確定時点を一緒に追加し、異動番号を返す。同じ異動の訂正が重なっても判断順と確定時点の順は一つに定まり、[指定時点の所属](../../../write-business-knowledge/assets/examples/retrospective-correction.md#指定時点の所属)が把握時点までの最新の判断を一つに決められる。[発効時点を訂正する](../../../write-business-knowledge/assets/examples/retrospective-correction.md#発効時点を訂正する)

#### 業務制約: 説明期間にある配布の所属を復元できる

[配布時の所属を照合できる期間と時点](../../../write-business-collaboration/assets/examples/correction-after-handoff.md#配布時の所属を照合できる期間と時点)の対象に一件でも残っている配布は、当時の所属の説明に使う確定済みの判断と結び付けられる状態を保つ。保持が必要かは判断の記録日からの経過日数では決まらない。配布担当が特定した社員・配布時点・宛先部署と、対象時点と把握時点をそろえて読める人事の異動判断がそろえば、訂正後も当時の説明を再現できる。

異動の訂正は配布を変更しない。配布を管理する側が対象の配布を示せる期間と、所属を復元できる期間がそろうことを確かめる。

## 根拠とBDDの対応

| 根拠 | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | BDD-CDM-001、BDD-CDM-002 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | クエリデータモデル |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/retrospective-correction.md) | クエリデータモデル |
| [BDD-BC-001](../../../write-business-collaboration/assets/examples/correction-after-handoff.md) | BDD-CDM-001 |

## 照合・決定待ち

未決。期間内に受けた照合の回答が期間を過ぎる場合、期間外の配布、当時の根拠を復元できない既存の配布で何を説明するかは、[業務連携の照合・決定待ち](../../../write-business-collaboration/assets/examples/correction-after-handoff.md#照合決定待ち)に従う。その答えで残す対象と期間が変わる。

## 物理設計への申し送り

同じ異動の訂正が競合しても、確定順を一意に保つ。履歴の整理には、配布側で説明期間内の配布を特定し、配布時に参照された判断を欠かさない条件が要る。

## BDD

社員番号 `E-12` は佐藤を指す。

### [BDD-CDM-001] 遡及訂正でも元の判断を残す

```gherkin
Given: 木村は2026年6月29日 10:00に、M-7で佐藤が総務部から調達部へ2026年7月3日 09:00に移ると確定した。
When: 木村が2026年7月5日 10:00に発効時点を2026年7月1日 09:00へ訂正する。
Then: 新しい判断が確定する。
And: M-7を返す。
And: 当初の判断は保たれる。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**After**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| **M-7** | **2** | **E-12** | **総務部** | **調達部** | **2026年7月1日 09:00** | **2026年7月5日 10:00** |

### [BDD-CDM-002] 再訂正の後にも一度目の訂正を説明できる

```gherkin
Given: M-7には当初の判断がある。
And: M-7には2026年7月5日 10:00に確定した発効時点の訂正がある。
When: 木村が2026年7月6日 10:00に発効時点を2026年7月2日 09:00へ再訂正する。
Then: 三件目の判断が確定する。
And: M-7を返す。
And: 当初の判断は保たれる。
And: 一度目の訂正は保たれる。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| M-7 | 2 | E-12 | 総務部 | 調達部 | 2026年7月1日 09:00 | 2026年7月5日 10:00 |

**After**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |
| M-7 | 2 | E-12 | 総務部 | 調達部 | 2026年7月1日 09:00 | 2026年7月5日 10:00 |
| **M-7** | **3** | **E-12** | **総務部** | **調達部** | **2026年7月2日 09:00** | **2026年7月6日 10:00** |
