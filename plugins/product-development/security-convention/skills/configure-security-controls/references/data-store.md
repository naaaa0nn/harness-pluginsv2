# データストア

**実行時のロールに、必要な表・列・行の操作だけを渡す。** 領収書の例では、専用 PostgreSQL DB に業務表と監査表を置く。通信は[通信](network.md)、アプリが組み立てる SQL は[アプリケーション](application.md#sql-は値をバインドし構造は原則固定クエリから選ぶ)、復元は [ID と権限の基盤](identity.md#バックアップと復元先を本番データとして扱う)で決める。

## 環境ごとに DB を分け、PUBLIC の権限を外す

本番と開発はインスタンス・認証・ネットワークを分ける。環境を同じ DB のスキーマで分けると、管理・復元の権限から本番データに届く。環境ごとに専用 DB を作り、同じ復元単位でよい業務表と監査表は別スキーマに置く。管理や復元の主体も独立させる場合はインスタンスを分ける。

DB の初期構築で `PUBLIC` の `CONNECT`・`TEMPORARY` と、`public` の `USAGE`・`CREATE` を外す。検索先は `pg_catalog, pg_temp` に固定し、業務の表と関数は `expense.receipt` のように修飾する。移行ツールに非修飾名が必要なら、信頼する所有者だけが作成できるスキーマを `search_path` の `pg_catalog` と `pg_temp` の間に置く。実行ロールは継承や切替でもそのスキーマに作成できないようにする。アップグレード後も実 ACL を読む。[PostgreSQL のスキーマと名前解決](https://www.postgresql.org/docs/18/ddl-schemas.html)

```sql
REVOKE ALL ON DATABASE expenses FROM PUBLIC;
ALTER DATABASE expenses SET search_path TO pg_catalog, pg_temp;
-- expenses に接続した管理者が実行
REVOKE ALL ON SCHEMA public FROM PUBLIC;
CREATE SCHEMA expense AUTHORIZATION expense_owner;
CREATE SCHEMA audit AUTHORIZATION expense_audit_owner;
-- 外した接続権と参照権を、使うロールにだけ渡す
GRANT CONNECT ON DATABASE expenses TO expense_app, expense_reader, expense_ops, expense_migrate;
GRANT USAGE ON SCHEMA expense TO expense_app, expense_reader;
```

## 所有者と実行ロールを分け、必要な操作だけを付与する

所有者は用途ごとの `NOLOGIN` ロールにする。移行用の主体だけが必要な間に所有者へ切り替え、終了後はログインと既存接続を閉じる。PostgreSQL 16 以降なら、所有者の所属を `WITH INHERIT FALSE, SET TRUE` にする。アプリ、読取、運用には所有者へ届く所属、`SUPERUSER`、`BYPASSRLS`、全表を読む定義済みロールを渡さない。

各作成ロールの関数に対するグローバルの既定 `PUBLIC EXECUTE` を外す。スキーマ別の既定 ACL ではグローバルの既定付与を取り消せない。[デフォルト権限](https://www.postgresql.org/docs/18/sql-alterdefaultprivileges.html)

作成者を明示し、新しいオブジェクトは用途と操作ごとに移行で付与する。運用者は所有者への切替と移行時だけの委任を管理する。既存の配布方法で同じ実効権限を保てるなら維持する。ロールから届く範囲は[実効権限の判断](../../../internal/actual-permissions/SKILL.md#db-のロールと権限)に従う。

所有者の権限で動く関数は原則作らない。呼び出し元に直接権限を追加する場合より許可する操作を絞れる場合だけ、専用の非ログイン所有者、固定 SQL と修飾名、固定 `search_path`、呼び出し元を絞った `EXECUTE` を備えた関数を作る。[関数の安全な定義](https://www.postgresql.org/docs/18/sql-createfunction.html)

## RLS で行を絞る表では、主体をトランザクションごとに渡す

本人の領収書だけを扱う表では、会社 ID と提出者 ID をキーと RLS の条件に含める。RLS は一覧・集計・バッチの行条件の漏れを補う。業務操作の可否はアプリで決める。一般の実行ロールには必要な `SELECT`・`INSERT` だけを付与し、金額の訂正は新しい出来事として記録する。領収書の ID と時刻はアプリが渡す。

```sql
ALTER TABLE expense.receipt ENABLE ROW LEVEL SECURITY;
ALTER TABLE expense.receipt FORCE ROW LEVEL SECURITY;
CREATE POLICY own_receipts ON expense.receipt TO expense_app, expense_reader
  USING (company_id = NULLIF(pg_catalog.current_setting('expense.company_id', true), '')::uuid
     AND employee_id = NULLIF(pg_catalog.current_setting('expense.employee_id', true), '')::uuid);
```

このポリシーは `WITH CHECK` を省くと挿入行にも同じ条件が効く。主体が未設定か空なら一致しない。一意制約と外部キーの照合は RLS の外で行われるので、テナント内で一意にしたいキーには会社 ID を含める。呼び出し元の権限で評価するビューは `security_invoker = true` にする。[PostgreSQL の RLS](https://www.postgresql.org/docs/18/ddl-rowsecurity.html)

アプリは認証と所属確認で得た ID を、要求ごとのトランザクション開始時にバインドする。読み取り、再試行、プール経由でも、アプリは会社 ID と提出者 ID を設定したトランザクション内で RLS の対象表に対する SQL を実行する。

```sql
SELECT pg_catalog.set_config('expense.company_id', $1::text, true),
       pg_catalog.set_config('expense.employee_id', $2::text, true);
```

末尾の `true` はトランザクションで値を失効させる。終了処理ができない物理接続は破棄する。PgBouncer の transaction pooling はトランザクション中の接続を確保する。セッションに依存する機能が要るなら session pooling を使い、主体は引き続きトランザクション内で設定する。[PgBouncer のプール方式](https://www.pgbouncer.org/features.html)

共有ロールを持つアプリが侵害されると、別会社の ID も設定され得る。そこまで分離が要るなら、会社別の DB 資格情報と発行・取得の権限を分け、DB が認証したロールから会社を決める。引き受けるのは、資格情報とプールを会社別に運用する手間である。

## 監査は、業務の変更と同じトランザクションで追記する

追記はアプリが行い、トリガーは置かない。監査の所有者は業務表の所有者から分ける。アプリには監査表の `INSERT` だけを渡し、監査担当には `SELECT` だけを渡す。アプリが ID・時刻・主体・操作・対象を渡し、挿入に失敗すれば業務変更もロールバックする。書き忘れはリポジトリのテストで見つける。

```sql
CREATE TABLE audit.receipt_event (
  id uuid PRIMARY KEY, occurred_at timestamptz NOT NULL,
  actor_id uuid NOT NULL, company_id uuid NOT NULL,
  receipt_id uuid NOT NULL, action text NOT NULL
);
GRANT USAGE ON SCHEMA audit TO expense_app, expense_ops;
GRANT INSERT ON audit.receipt_event TO expense_app;
GRANT SELECT ON audit.receipt_event TO expense_ops;
```

アプリが侵害されると、監査表への追記を省いたり、偽った内容を記録したりすることは防げない。そこまで証拠が要るなら、DB が観測した事実や、アプリとは独立して要求を受け付けるコンポーネントが観測した事実を、アプリとは別の権限で受ける記録先へ送る。アプリが送った申告だけでは欠落や虚偽を判定できない。

## 接続を主体や用途ごとに認証する

マネージド DB は実行主体ごとに短命の DB 認証を選ぶ。RDS for PostgreSQL なら IAM 認証を有効にし、`rds_iam` を対象 DB ログインに付け、IAM の `rds-db:connect` は DB リソース ID とログインの組に絞る。pgxpool の `BeforeConnect` などで物理接続ごとにトークンを発行する。トークンの期限はログインに効く。失効時は開いている接続も閉じる。[RDS IAM 認証](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.IAMDBAuth.html)

自前 PostgreSQL は `password_encryption = 'scram-sha-256'` と用途別の HBA 許可行を使う。先に一致する許可行を認証付きにし、残りを拒否する。パスワードは用途別に発行し、期限と更新を持たせる。[HBA の照合順序](https://www.postgresql.org/docs/18/auth-pg-hba-conf.html)

## 接続枠と時間に上限を置く

アプリが接続枠を使い切っても運用と復旧ができるように枠を予約する。例では読み取り・書き込みの各プールを4接続、デプロイ中も最大3レプリカとし、各ロールを12接続、DB 全体を40接続にする。プール待ちを要求期限に含める。ロールの DB 別設定で `lock_timeout = '500ms'`、`statement_timeout = '3s'`、`idle_in_transaction_session_timeout = '5s'` を始めの値にする。PostgreSQL 17 以降では総時間にも `transaction_timeout` を設定できる。長い集計と移行には別の枠と期限を割り当てる。[クライアント既定値](https://www.postgresql.org/docs/18/runtime-config-client.html)

## DB 内の SQL は値をバインドし、ログに残す値を抑える

DB 内で動的 SQL が要る場合も、値は `EXECUTE … USING` で渡し、識別子は許可したものから選んで `format('%I', …)` で引用する。既定は固定 SQL とし、拡張も管理用の移行経路で承認したものだけを入れる。

診断にはクエリ名、要求 ID、成否、SQLSTATE を使う。DB は文・引数・時間による全文採取を抑える。例は `log_statement = 'none'`、`log_min_error_statement = 'panic'`、`log_parameter_max_length = 0`、`log_parameter_max_length_on_error = 0`、`log_min_duration_statement = -1`、`log_min_duration_sample = -1`、`log_transaction_sample_rate = 0`。DB のエラーメッセージ本文に値が残り得るため、生の DB ログの閲覧者を絞る。値の永続化を禁止する場合は、許可した属性だけを保存前に取り出せる基盤を選ぶ。引き受けるのは、元の SQL と値を使う診断が難しくなること。[PostgreSQL のログ設定](https://www.postgresql.org/docs/18/runtime-config-logging.html)
