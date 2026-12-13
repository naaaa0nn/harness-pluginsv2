# 部署宛てのお知らせの照会

社員は閲覧時点に所属する部署に公開されたお知らせを取得できる。[閲覧の業務知識](../../../write-business-knowledge/assets/examples/read-centered.md)

## 取得仕様

### 本人が読めるお知らせを確認する

本人からの要求は閲覧時点の所属に向けて公開済みのお知らせを返す。一件はお知らせ一件で、対象がなければ0件を返す。本人と確認できない要求には結果を渡さず、閲覧を拒む。所属だけが特定できない場合も集合は渡せない。宛先部署または公開時点を確認できない個別のお知らせは除き、残りの判定を続ける。読み取り元全体が閲覧時点までの確定を含むと確認できない場合は、0件ではなく確認待ちを返す。

## 読み取り元と実現可否

人事の異動判断から社員の閲覧時点の所属を求める。[指定時点の所属](../../../write-business-knowledge/assets/examples/retrospective-correction.md#指定時点の所属)に従い、対象時点と把握時点にはともに閲覧時点を使う。広報の公開記録から閲覧時点に公開済みで、宛先部署がその所属と一致するお知らせだけを選ぶ。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `transfer_decisions` | [人事の異動判断](../../../write-persistence/assets/examples/effective-and-recorded-time.md) |

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 広報の公開記録 | お知らせ番号、宛先部署、公開時点 | 範囲の外: [お知らせの業務知識](../../../write-business-knowledge/assets/examples/read-centered.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-BK-001](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-QDM-001 |
| [BDD-BK-002](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-QDM-002 |
| [BDD-BK-003](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-QDM-003 |
| [BDD-BK-004](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-QDM-004 |
| [BDD-BC-001](../../../write-business-collaboration/assets/examples/read-without-transfer.md) | BDD-QDM-002 |
| [BDD-UJ-003](../../../write-use-case/assets/examples/immediate-setting.md) | BDD-QDM-001、BDD-QDM-002 |

## 照合・決定待ち

該当なし。ここで扱う保証に関して、照合・決定を待つ論点はない。

## 物理設計への申し送り

人事と広報がそれぞれどの時点までの確定を返せるかを確認し、食い違う時点の事実を同じ結果に組み合わせない。

## BDD

### [BDD-QDM-001] 異動発効の直前は旧部署宛てを返す

```gherkin
Given: 佐藤の異動M-7は2026年7月3日 09:00に発効する予定として確定済みで、AとBは公開済みである。
When: 佐藤本人が2026年7月3日 08:59に照会する。
Then: Aだけを返す。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| B | 調達部 | 2026年6月30日 10:00 |

**取得結果**

| お知らせ番号 |
| --- |
| A |

### [BDD-QDM-002] 同じ公開記録でも異動の発効時点から新部署宛てを返す

```gherkin
Given: 佐藤の異動M-7は2026年7月3日 09:00に発効する予定として確定済みで、AとBは公開済みである。
When: 佐藤本人が2026年7月3日 09:00に照会する。
Then: Bだけを返す。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| B | 調達部 | 2026年6月30日 10:00 |

**取得結果**

| お知らせ番号 |
| --- |
| B |

### [BDD-QDM-003] 本人の部署にお知らせがなければ0件

```gherkin
Given: 2026年7月3日 09:00の佐藤の所属は調達部で、総務部宛てのAと宛先不明のCが公開済みである。
When: 佐藤本人が自分のお知らせを照会する。
Then: 閲覧を受け付け、0件を返す。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| C | 不明 | 2026年6月30日 10:00 |

**取得結果**

| お知らせ番号 |
| --- |
| （行なし） |

### [BDD-QDM-004] 本人と確認できないときは件数を渡さない

```gherkin
Given: 2026年7月3日 09:00の佐藤の所属は調達部で、総務部宛てのAと宛先不明のCが公開済みである。
When: 鈴木が佐藤のお知らせを照会する。
Then: 閲覧を拒み、件数も対象も渡さない。
NOTE: Rule: [お知らせを読む](../../../write-business-knowledge/assets/examples/read-centered.md#お知らせを読む)
Reason: 要求者と対象者が一致しない。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | 佐藤 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| C | 不明 | 2026年6月30日 10:00 |

**取得結果**

| 拒む理由 |
| --- |
| 本人と確認できない |
