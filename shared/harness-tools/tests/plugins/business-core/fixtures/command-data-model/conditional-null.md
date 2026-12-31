# 設定のコマンドデータモデル

## 記録する事実と時点

| 性質 | 論理テーブル | 種類 | 根拠 |
|---|---|---|---|
| 業務 | `settings` | リソース | 設定の業務知識 |

## 論理テーブル

### `settings`（設定）

種類：リソース。
設定の現在状態。

| 列 | 型 | NULL | キー | 意味 |
|---|---|---|---|---|
| `setting_id` | uuid | 不可 | PK | 設定 |
| `status` | text | 不可 |  | 現在状態。値：`active`（有効）、`completed`（完了） |
| `completed_at` | timestamptz | 可 |  | 完了日時。完了前は NULL |
| `is_deleted` | boolean | 不可 |  | 削除表示 |
| `optional_value` | text | 可 |  | 種類Aの場合に必要、その他はNULL |

```mermaid
erDiagram
    settings["settings（リソース）"] {
        uuid setting_id PK "NOT NULL。設定"
        text status "NOT NULL。現在状態。active（有効）|completed（完了）"
        timestamptz completed_at "NULL可。完了日時。完了前は NULL"
        boolean is_deleted "NOT NULL。削除表示"
        text optional_value "NULL可。種類Aの場合に必要、その他はNULL"
    }
```

## 保存の保証

該当なし。検査の題材なので扱わない。

### 操作の競合

該当なし。検査の題材なので扱わない。

### 所与の読み取り元

該当なし。検査の題材なので扱わない。

## 未決事項

該当なし。検査の題材なので扱わない。

## BDD

### [BDD-ROOM-RESERVATION-001] 設定を完了する

```gherkin
Given: 設定S-1は有効である
When: 2026年10月1日 10:00に設定S-1を完了する
Then: 設定S-1は完了になる
And: 完了日時が確定する
```

#### データの状態

**Before**

**`settings`**

| setting_id | status | completed_at | is_deleted | optional_value |
|---|---|---|---|---|
| S-1 | active | ― | false | ― |

**After**

**`settings`**

| setting_id | status | completed_at | is_deleted | optional_value |
|---|---|---|---|---|
| S-1 | **completed** | **2026年10月1日 10:00** | false | ― |
