# 申込フォームの定義のクエリ

業務領域ID: `APPLICATION-FORM-DEFINITION`

申込者は開始時の版に沿って回答を続けるために、その版の設問と分岐を受け取る。[フォーム定義の業務知識](../../../write-business-knowledge/assets/examples/definition.md)

## 取得仕様

### 回答開始時のフォームを取得する

定義のクエリは、開始時のフォーム番号と版番号の組を受け取り、一件の設問と分岐を返す。成立済みの版の内容は変わらないため、指定版を読めれば後発の版まで反映されている必要はない。

| 確かめた事実 | 結果 |
| --- | --- |
| 再開時に開始時のフォーム番号または版番号を確認できない | 開始版を確認できず、定義のクエリに進めない |
| 組を指定したが、読み取り元に指定版の確定が反映されたか確認できない | 指定版の取得待ち |
| 組を指定し、クエリの時点までの確定を確認できるが、該当する版がない | 指定版なし |
| 組を指定し、指定版の定義を読める | 指定版の設問と分岐 |

開始版の定義が取得できても、次の設問を確認できなければ回答は再開できない。続きの位置は申込の業務が扱う。別の版で回答を続けると設問の経路が変わる。

## 読み取り元と実現可否

開始時のフォーム番号と版番号が分かれば、form_versions の form_id と version の組で definition を取得できる。回答番号から開始版と次の設問を引ける読み取り元は、この資料で確認できた範囲にはない。

| 読むテーブル | 持ち主の資料 |
| --- | --- |
| `form_versions` | [永続化の定義](../../../write-persistence/assets/examples/fixed-version.md) |

## 読み取りの根拠との対応

| 読み取りの根拠 | この資料のBDD |
| --- | --- |
| [BDD-APPLICATION-FORM-DEFINITION-009](../../../write-persistence/assets/examples/fixed-version.md) | BDD-APPLICATION-FORM-DEFINITION-013 |
| [BDD-APPLICATION-FORM-DEFINITION-004](../../../write-business-collaboration/assets/examples/retain-started-version.md) | BDD-APPLICATION-FORM-DEFINITION-013、BDD-APPLICATION-FORM-DEFINITION-014、BDD-APPLICATION-FORM-DEFINITION-015、BDD-APPLICATION-FORM-DEFINITION-017 |
| [BDD-APPLICATION-FORM-DEFINITION-006](../../../write-use-case/assets/examples/resume-on-original-version.md) | BDD-APPLICATION-FORM-DEFINITION-013 |
| [成立済みの版を置く `form_versions` の定義](../../../write-persistence/assets/examples/fixed-version.md#form_versions) | BDD-APPLICATION-FORM-DEFINITION-016 |

## 照合・決定待ち

要照合。指定版が見つからないとき、定義の読み取り元がクエリの時点までの確定を含むと確認する根拠を確かめる。

未決。回答番号から開始時のフォーム番号・版番号と続きの設問を解決する経路は[申込の業務連携](../../../write-business-collaboration/assets/examples/retain-started-version.md#照合決定待ち)に戻す。定義のクエリでは、開始時の組が確認できた場合の取得と、確認できない場合に版を選べないことまでを確かめる。

## 物理設計への申し送り

該当なし。回答番号を指定する経路は必要な事実の確定後に申し送る。

## BDD

### [BDD-APPLICATION-FORM-DEFINITION-013] 新しい版が成立していても開始した版を返す

```gherkin
Given: 6月1日10時に林はF-1の版2でANS-7を始めた。
And: 林は設問1の回答後に中断した。
And: 12時に版3が成立した。
And: 開始時のF-1の版2を確認できる。
When: 13時の再開で開始時のF-1の版2を指定して定義の取得を求める。
Then: F-1の版2の設問と分岐を返す。
And: 設問2の「はい」の行き先は設問3である。
```

#### データの状態

**Before**

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |
| F-1 | 3 | 設問1→設問2→設問3→設問4（各 はい・いいえ）。設問2の「はい」は設問4へ |
| F-2 | 2 | 設問4（はい・いいえ） |

**取得結果**

| フォーム | 版 | 定義 |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |

### [BDD-APPLICATION-FORM-DEFINITION-014] 開始版の確定を読めないときは指定版の取得待ち

```gherkin
Given: 回答ANS-7の開始版はF-1の版2だと確認できる。
And: 定義の読み取り元では版3しか読めない。
And: 版2の確定が反映されたかはクエリ側で確認できない。
When: 6月1日13時の再開で開始時のF-1の版2を指定して定義の取得を求める。
Then: 指定版の取得待ちと返す。
```

#### データの状態

**Before**

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 3 | 設問1→設問2→設問3→設問4（各 はい・いいえ）。設問2の「はい」は設問4へ |

**取得結果**

| 確認結果 |
| --- |
| 指定版の取得待ち |

### [BDD-APPLICATION-FORM-DEFINITION-015] 開始版が不明なら定義のクエリに進めない

```gherkin
Given: 6月1日13時、ANS-7の再開に使うフォーム番号F-1は分かる。
And: 開始時の版番号を確認できない。
When: 申込の業務が定義のクエリに渡すフォーム番号と版番号を確かめる。
Then: 開始版を確認できない。
And: 定義のクエリに進めない。
And: F-1の版3で補わない。
```

#### データの状態

**Before**

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |
| F-1 | 3 | 設問1→設問2→設問3→設問4（各 はい・いいえ）。設問2の「はい」は設問4へ |

**取得結果**

| クエリへの入力の確認結果 |
| --- |
| 開始版を確認できず、定義のクエリに進めない |

### [BDD-APPLICATION-FORM-DEFINITION-016] 確定を読めていて該当する版がなければ指定版なし

```gherkin
Given: 6月1日13時までのF-1の定義の確定をクエリ側で読めている。
And: 成立済みの版は2と3である。
When: 6月1日13時にF-1の版4を指定して定義の取得を求める。
Then: 指定版なしと返す。
```

#### データの状態

**Before**

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |
| F-1 | 3 | 設問1→設問2→設問3→設問4（各 はい・いいえ）。設問2の「はい」は設問4へ |

**取得結果**

| 確認結果 |
| --- |
| 指定版なし |

### [BDD-APPLICATION-FORM-DEFINITION-017] 次の設問が不明でも指定版の定義は取得できる

```gherkin
Given: 6月1日13時、ANS-7の開始版はF-1の版2と確認できる。
And: F-1の版2の定義をクエリ側で読める。
And: 申込の業務では次の設問を確認できない。
When: 申込の業務がF-1の版2を指定して定義の取得を求める。
Then: F-1の版2の設問と分岐を返す。
And: 次の設問を特定できないため、申込の業務は回答を再開できない。
```

#### データの状態

**Before**

**`form_versions`**

| form_id | version | definition |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |

**取得結果**

| フォーム | 版 | 定義 |
| --- | --- | --- |
| F-1 | 2 | 設問1→設問2→設問3（各 はい・いいえ）。設問2の「はい」は設問3へ |
