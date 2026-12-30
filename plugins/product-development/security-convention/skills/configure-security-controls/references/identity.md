# ID と権限の基盤

**人と処理を個別の主体にし、必要な対象への操作だけを、失効できる形で渡す。** 設定の許可行からロールの割当・借用・失効までを[実効権限の判断](../../../internal/actual-permissions/SKILL.md)でたどる。

## 処理ごとに実行 ID と権限を分ける

受付には非公開の入力領域への新規保存、取得処理には入力の読み取りだけを与える。解析本体にストレージ権限を渡さず、加工済みのファイルを保存する処理も分ける。AWS ECS では別タスク定義の `taskRoleArn` を使い、ECS 側の取得やログ出力に使う `executionRoleArn` と分ける。ロールの信頼先は ECS タスクに絞り、発行元アカウントを条件にする。例えば S3 の受付用ポリシーは専用の prefix への `s3:PutObject` と `s3:if-none-match` の `*` を許し、受付は `If-None-Match: *` を付ける。[S3 の条件付き書き込み](https://docs.aws.amazon.com/AmazonS3/latest/userguide/conditional-writes-enforce.html)

Cloud Run ならサービスごとに `serviceAccountName` を分け、受付は専用バケットの `roles/storage.objectCreator`、取得は対象バケットの `storage.objects.get` だけを含むロールを使う。実行 ID の追加と割当を管理者が担い、デプロイ主体の `iam:PassRole` や `iam.serviceAccounts.actAs` も特定の実行 ID に絞る。処理を分けた分だけロールと割当を保守する。

## 短命の資格情報を優先し、漏えい時は発行と利用を別々に止める

クラウド API を呼び出す処理は、割り当てられた実行 ID の短命資格情報を使う。鍵しか受け付けない外部サービスでは、用途専用の秘密を秘密管理に登録し、例として Cloud Run の実行 ID にその秘密だけの `roles/secretmanager.secretAccessor` を付ける。[処理への受け渡し](runtime.md#秘密は要る処理にだけ読み取り専用で渡す)を絞る。

交換時は外部サービスで新しい資格情報を有効にし、クライアントに資格情報を再読み込みさせ、外部サービスで古い資格情報を無効にする。漏えい時は新規発行と既発行トークン・既存接続の利用を別々に止める。複数鍵を同時に使えない連携先では、交換に伴う停止を引き受ける。公開専用の発行条件は[ビルドと配布](build-and-release.md#公開先には短命の資格情報を優先する)で決める。[AWS の既発行セッションの失効](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_use_revoke-sessions.html)

## 人の平時の権限を絞り、昇格に承認と期限を付ける

個人の連携 ID とフィッシング耐性のある MFA を使い、平時の権限は運用メタデータの参照などに限る。緊急の昇格は対象を限定し、別の承認者、理由、期限を必要とする。例えば Google Cloud PAM では対象プロジェクトの復旧ロールに `maxRequestDuration: 1800s` を設定する。申請者や復旧ロールが承認条件を変えられないようにし、付与・操作・失効は変更主体が消せない記録先に送る。承認待ちを引き受ける。IdP 障害時も復旧が要るなら、個人へ帰属できる記録と期限を持つ独立した非常用経路を設ける。[Google Cloud PAM の Entitlement](https://docs.cloud.google.com/iam/docs/reference/pam/rest/v1/projects.locations.entitlements)

## バックアップと復元先を本番データとして扱う

本番の復旧演習は本番相当の隔離先で行う。復旧の担当だけに、対象の復元・復号・隔離先への接続を期限付きで渡す。スナップショットのコピー・共有・出力、鍵の利用、復元先の認証変更も実効権限に含める。RDS なら `StorageEncrypted: true`、本番用の `KmsKeyId` を指定し、保持期間を復旧要件から決める。自前の論理バックアップで全件が要る場合は、対象の `USAGE`・`SELECT` と必要な `BYPASSRLS` を専用処理に限る。[pg_dump の権限と RLS](https://www.postgresql.org/docs/18/app-pgdump.html)

## 開発環境から本番データへの経路を作らない

開発用 DB は本番と同じ移行と合成データで作る。開発側のロールやネットワークから本番スナップショット・鍵・復元先への経路を作らない。開発環境で本物の調査対象が必要なら、持ち出す範囲と隔離をデータの責任者が決める。
