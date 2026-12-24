# 部署宛てのお知らせのクエリ

業務領域ID: `NOTICE-VIEWING`

社員は閲覧時点に所属する部署に公開されたお知らせを取得できる。[閲覧の業務知識](../../../write-business-knowledge/assets/examples/read-centered.md)

## 取得仕様

### 本人が読めるお知らせを確認する

本人からの要求には、閲覧時点の所属部署に向けて公開済みのお知らせを返す。対象がないと確かめられた場合は0件である。宛先未設定が確定しているお知らせは対象から外す。

閲覧時点までの所属と公開の確定を読めたと確認できない場合や、候補のお知らせの判定に必要な宛先・公開時点を読み取れない場合は、閲覧全体を確認待ちとして再確認を促す。本人と確認できない要求は拒み、お知らせも件数も渡さない。所属の確定を読めても所属部署を特定できない場合の拒否は[お知らせを読む](../../../write-business-knowledge/assets/examples/read-centered.md#お知らせを読む)に従う。対象となる社員を特定できない要求への応答は未決である。

## 読み取り元と実現可否

この見本は、佐藤（社員番号E-12）の異動M-7の最初の判断が確定した後の閲覧を扱う。社員番号を transfer_decisions の employee と照合し、異動M-7の判断から閲覧時点の所属を求める。[指定時点の所属](../../../write-business-knowledge/assets/examples/retrospective-correction.md#指定時点の所属)に従い、対象時点と把握時点にはともに閲覧時点を使う。広報の公開記録から閲覧時点に公開済みで、宛先部署がその所属と一致するお知らせだけを選ぶ。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `transfer_decisions` | [人事の異動判断](../../../write-persistence/assets/examples/effective-and-recorded-time.md) |

| 所与の読み取り元 | 読む事実 | 持ち主 |
| --- | --- | --- |
| 広報の公開記録 | お知らせ番号、宛先部署、公開時点 | 範囲の外: [お知らせの業務知識](../../../write-business-knowledge/assets/examples/read-centered.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-NOTICE-VIEWING-001](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-NOTICE-VIEWING-008 |
| [BDD-NOTICE-VIEWING-002](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-NOTICE-VIEWING-009 |
| [BDD-NOTICE-VIEWING-003](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-NOTICE-VIEWING-010 |
| [BDD-NOTICE-VIEWING-004](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-NOTICE-VIEWING-011 |
| [BDD-NOTICE-VIEWING-005](../../../write-business-knowledge/assets/examples/read-centered.md) | BDD-NOTICE-VIEWING-012 |
| [BDD-NOTICE-VIEWING-006](../../../write-business-collaboration/assets/examples/read-without-transfer.md) | BDD-NOTICE-VIEWING-009 |
| [BDD-NOTICE-SETTING-007](../../../write-use-case/assets/examples/immediate-setting.md) | BDD-NOTICE-VIEWING-008、BDD-NOTICE-VIEWING-009 |
| [閲覧の未達と回復](../../../write-use-case/assets/examples/immediate-setting.md#未達と回復) | BDD-NOTICE-VIEWING-012、BDD-NOTICE-VIEWING-013 |

## 照合・決定待ち

要照合。人事と広報の読み取り元が閲覧時点までの確定を含むことを、どの根拠で確認できるかを確かめる。

未決。対象となる社員を特定できない要求への応答は、閲覧受付が決める。

## 物理設計への申し送り

人事と広報がそれぞれどの時点までの確定を返せるかを確認し、食い違う時点の事実を同じ結果に組み合わせない。

## BDD

### [BDD-NOTICE-VIEWING-008] 異動発効の直前は旧部署宛てを返す

```gherkin
Given: クエリ側は2026年7月3日08:59までの人事の確定を読めている。
And: クエリ側は2026年7月3日08:59までの広報の確定を読めている。
And: 異動M-7は同日09:00発効である。
And: Aは公開済みである。
And: Bは公開済みである。
When: 佐藤本人が2026年7月3日 08:59にお知らせの閲覧を求める。
Then: Aだけを返す。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| B | 調達部 | 2026年6月30日 10:00 |

**取得結果**

| お知らせ番号 |
| --- |
| A |

### [BDD-NOTICE-VIEWING-009] 同じ公開記録でも異動の発効時点から新部署宛てを返す

```gherkin
Given: クエリ側は2026年7月3日09:00までの人事の確定を読めている。
And: クエリ側は2026年7月3日09:00までの広報の確定を読めている。
And: 異動M-7は同日09:00発効である。
And: Aは公開済みである。
And: Bは公開済みである。
When: 佐藤本人が2026年7月3日 09:00にお知らせの閲覧を求める。
Then: Bだけを返す。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| B | 調達部 | 2026年6月30日 10:00 |

**取得結果**

| お知らせ番号 |
| --- |
| B |

### [BDD-NOTICE-VIEWING-010] 本人の部署にお知らせがなければ0件

```gherkin
Given: クエリ側は2026年7月3日09:00までの人事の確定を読めている。
And: クエリ側は2026年7月3日09:00までの広報の確定を読めている。
And: 佐藤は調達部所属である。
And: 公開済みのお知らせは総務部宛てのAと宛先未設定が確定しているCだけである。
When: 佐藤本人が2026年7月3日09:00に自分のお知らせの閲覧を求める。
Then: 閲覧を受け付ける。
And: 0件を返す。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| C | 未設定（確定） | 2026年6月30日 10:00 |

**取得結果**

| お知らせ番号 |
| --- |
| （行なし） |

### [BDD-NOTICE-VIEWING-011] 本人と確認できないときは件数を渡さない

```gherkin
Given: クエリの対象は佐藤（E-12）である。
And: 要求者の鈴木（E-13）は対象の社員と一致しない。
When: 鈴木が佐藤のお知らせの閲覧を求める。
Then: 閲覧を拒む。
And: 件数を渡さない。
And: 対象を渡さない。
NOTE: Rule: [お知らせを読む](../../../write-business-knowledge/assets/examples/read-centered.md#お知らせを読む)
Reason: 要求者と対象者が一致しない。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| C | 読み取れない | 2026年6月30日 10:00 |

**取得結果**

| 拒む理由 |
| --- |
| 本人と確認できない |

### [BDD-NOTICE-VIEWING-012] 公開済みのお知らせの宛先を読めなければ確認待ち

```gherkin
Given: クエリ側は2026年7月3日09:00までの人事の確定を読めている。
And: クエリ側は同時点までの公開済みのお知らせA・Cを読めている。
And: Cの宛先は読み取れない。
And: Cの宛先が未設定かどうかも確認できない。
When: 佐藤本人が2026年7月3日09:00に自分のお知らせの閲覧を求める。
Then: 閲覧全体を確認待ちとする。
And: お知らせを渡さない。
And: 件数を渡さない。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |
| C | 読み取れない | 2026年6月30日 10:00 |

**取得結果**

| 確認結果 |
| --- |
| 確認待ち |

### [BDD-NOTICE-VIEWING-013] 公開記録が閲覧時点までそろうか分からなければ確認待ち

```gherkin
Given: クエリ側は2026年7月3日09:00までの人事の確定を読めている。
And: 広報の公開記録は同日08:59までしか読めていない。
And: Aの公開を確認できる。
When: 佐藤本人が2026年7月3日09:00に自分のお知らせの閲覧を求める。
Then: 閲覧全体を確認待ちとする。
And: お知らせを渡さない。
And: 件数を渡さない。
```

#### データの状態

**Before**

**`transfer_decisions`**

| transfer_id | sequence | employee | from_department | to_department | effective_at | recorded_at |
| --- | --- | --- | --- | --- | --- | --- |
| M-7 | 1 | E-12 | 総務部 | 調達部 | 2026年7月3日 09:00 | 2026年6月29日 10:00 |

**所与: 広報の公開記録**

| お知らせ番号 | 宛先部署 | 公開時点 |
| --- | --- | --- |
| A | 総務部 | 2026年6月30日 10:00 |

**取得結果**

| 確認結果 |
| --- |
| 確認待ち |
