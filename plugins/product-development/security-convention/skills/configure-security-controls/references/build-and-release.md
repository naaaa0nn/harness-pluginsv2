# ビルドと配布

**公開・配備・IaC の適用に使う資格情報は、保護されたジョブだけに発行する。** 秘密も本番の権限も守るデータもない試作には、ここで扱う本番配備の承認や資格情報の分離は要らない。設定例の名前、ID、ref は導入先の値に置き換える。

## 外部 PR・ビルド・公開のジョブを分ける

**レビュー前のコードや依存のビルド処理を実行するジョブには、必要なソースの読み取りだけを許す。** GitHub Actions では既定を `permissions: {}` にし、ジョブは別の使い捨てランナーで動かす。Secrets と本番の権限を使うジョブは分離し、そのジョブで外部 Action やビルド時の依存コードを実行しない。外部のコードを権限付きの `pull_request_target` で実行しない。

ビルドは保護されたブランチの承認済み commit から行う。公開ジョブは未信頼のキャッシュを使わず、同じ run の成果物 ID と digest を照合し、成果物を組み立て直さずに公開する。[GitHub Actions の安全な利用](https://docs.github.com/en/actions/reference/security/secure-use)

| ジョブ | 入力 | GitHub の権限例 |
|---|---|---|
| PR の検査 | 候補 commit。必須判定の定義は審査済みの workflow とポリシーから取る | `contents: read` |
| ビルド | 保護ブランチの commit と承認済み lockfile | `contents: read` |
| 公開 | ビルドの成果物 ID と digest | `id-token: write` |

Python パッケージの例では、ビルドで wheel を作り、実際に配布する版と固定済みの実行時依存から SBOM を作る。成果物 ID、配布ファイルのハッシュ一覧の digest、run、commit を結び付け、公開ジョブでハッシュ一覧と実ファイルを照合する。SBOM と digest はサポート期間と照らして保持し、CI の保持期限を超えるなら削除権限を分けた保存先へ移動する。公開ジョブでは公開対象のコードを実行せず、検証済みのファイルを指定して公開する。

## 必須検査の定義を、候補側が変えられない所に固定する

保護ブランチの ruleset で PR とコードオーナーのレビューを要求し、workflow・実行スクリプト・検査ポリシー・所有者定義・依存設定をレビュー対象にする。

必須検査の起動と定義は、次のどちらかで固定する。

- 対応する契約なら組織 ruleset の `Require workflows to pass before merging` で、別管理の repository の保護ブランチと workflow に固定する。
- 審査済みの定義で検査する外部 CI を用意し、その結果を受け取る ruleset の発行元を専用 GitHub App に固定する。PR の変更者や PR のコードを実行するジョブには、必須チェックの結果を発行する資格情報を渡さない。

どちらの方式でも、対象 commit と必須検査の結果を照合し、スキップしたジョブを合格に数えない。[必須 workflow の設定](https://docs.github.com/en/code-security/how-tos/secure-at-scale/configure-organization-security/configure-specific-tools/enforce-dependency-review)・[必須チェックの発行元](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#require-status-checks-to-pass-before-merging)

## 公開は、run・commit・digest を承認してから通す

公開の Environment は許すブランチやタグを絞り、承認者を置いて自己承認と管理者 bypass を止める。公開の承認には run・commit・成果物の digest を記録し、公開や配備を行うジョブが、成果物を受理する直前に実際の値を承認記録と照合する。承認待ちと、空のランナーで依存を準備する時間を引き受ける。利用プランで必要な条件を強制できなければ、強制可能な公開経路に替える。[GitHub Environment](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)

## 公開先には短命の資格情報を優先する

公開先の資格情報を得るジョブに `id-token: write` を付け、公開先は発行者、audience、リポジトリ、workflow と、対応する ref・Environment の条件を照合する。クラウドへの配備は以下の信頼設定を使う。PyPI なら Trusted Publisher に GitHub の所有者・リポジトリ・workflow ファイル名・公開用 Environment を登録し、発行された `aud=pypi` のトークンを短命の資格情報に交換する。切替後は旧鍵を利用先で失効させる。短命の方式に対応しない公開先では、鍵の対象・期限・失効手段・引き受ける人を決めてから利用する。[PyPI の Trusted Publisher 設定](https://docs.pypi.org/trusted-publishers/adding-a-publisher/)

## AWS と Google Cloud の配備用 OIDC

アプリの配置、IaC の plan、IaC の apply に別の実行主体と GitHub Environment を割り当てる。アプリ配置用の主体には対象サービスの成果物を更新する権限と、必要なら指定された実行 ID の割当だけを許す。IAM・ネットワーク・OIDC の信頼設定の変更、state の参照と更新、apply 用の主体の借用は許可しない。apply 用の主体にも自分の信頼設定や承認条件を変更できる権限は渡さない。

GitHub Actions の例では、配備ジョブに `environment: production-app` と `permissions: {id-token: write}` を付け、Environment の deployment branches and tags で `main` だけを許す。Environment の既定の `sub` はブランチを含まないため、クラウドでも `ref` を別に照合する。付与条件を定義する workflow は保護し、複数の workflow に同じ Environment を使わせるときは、許可した workflow の識別子も信頼条件に含める。[GitHub の OIDC claims](https://docs.github.com/en/actions/reference/security/oidc)・[配備保護ルール](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)

### AWS IAM ロールの信頼ポリシー

GitHub OIDC provider の IAM 登録を前提に、ロールの信頼ポリシーを次のように設定する。例の `sub` は immutable subject 形式である。既存 repository で別の subject 形式を使う場合は、現在の形式に合わせて完全一致させる。

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {
      "Federated": "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com"
    },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
        "token.actions.githubusercontent.com:sub": "repo:example-org@123456/example-app@789012:environment:production-app",
        "token.actions.githubusercontent.com:repository_owner_id": "123456",
        "token.actions.githubusercontent.com:repository_id": "789012",
        "token.actions.githubusercontent.com:ref": "refs/heads/main",
        "token.actions.githubusercontent.com:environment": "production-app"
      }
    }
  }]
}
```

AWS IAM では GitHub OIDC の `sub` が必須で、`ref` や `environment` などの個別条件キーも使える。保護された再利用 workflow に限る場合は `token.actions.githubusercontent.com:job_workflow_ref` も完全一致にする。[AWS の信頼ポリシー](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_create_for-idp_oidc.html)・[AWS の条件キー](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_iam-condition-keys.html)

### Google Cloud Workload Identity Federation

アプリ配置専用の pool `github-app` に、GitHub の OIDC provider `github` を一つ登録する。issuer は `https://token.actions.githubusercontent.com/`。allowed audiences は空にして、トークンの audience に provider の正規リソース名を使う。provider に次を設定する。

| 設定 | 値 |
|---|---|
| Attribute mapping | `google.subject=assertion.sub,attribute.repository_id=assertion.repository_id` |
| Attribute condition | `assertion.repository_owner_id == '123456' && assertion.repository_id == '789012' && assertion.ref == 'refs/heads/main' && assertion.environment == 'production-app'` |

アプリ配備用サービスアカウントに `roles/iam.workloadIdentityUser` を付ける対象は `principalSet://iam.googleapis.com/projects/111122223333/locations/global/workloadIdentityPools/github-app/attribute.repository_id/789012`。パスには pool を持つプロジェクトの番号を使う。plan と apply も、それぞれ用途専用の pool とサービスアカウントで信頼条件を絞る。保護された再利用 workflow に限る場合は provider の条件に `assertion.job_workflow_ref` の完全一致を加える。[Google Cloud の配備パイプラインの設定](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines)

## IaC の plan と apply は、別の ID と承認で動かす

レビュー前は静的検査か、合成データを持つ隔離環境の plan まで行う。実環境を読む plan は、構成・モジュール・provider・実行手順を審査した後に作る。plan 用の ID に実環境の変更権限は渡さず、必要な API の参照、対象 state の読み取り、必要な lock の操作に限る。apply 用の ID は別の承認の後に発行し、対象環境の変更と state の更新だけを許す。バックエンドの初期化や移行に必要な権限は、バックエンドの管理者に分ける。

**state は環境や変更範囲ごとにリモートバックエンドで分け、参照先と鍵の利用を制限する。** たとえば S3 の対象キーでは plan に state オブジェクトの `s3:GetObject`、apply に同じキーの `s3:PutObject` も与える。`s3:ListBucket` は対象 prefix、`use_lockfile` に必要な `s3:GetObject`・`s3:PutObject`・`s3:DeleteObject` は lock オブジェクトに限る。

保存した plan は state と同じく秘密を含みうるため、PR のコメント、ログ、一般の CI 成果物に載せない。承認した commit・plan の digest・対象バックエンドを apply の直前に照合する。state が変わったら plan と承認を取り直す。[Terraform plan](https://developer.hashicorp.com/terraform/cli/commands/plan)・[機密データ](https://developer.hashicorp.com/terraform/language/manage-sensitive-data)・[S3 バックエンドの権限](https://developer.hashicorp.com/terraform/language/backend/s3)

## 緊急の変更は、一件ずつ承認し期限で止める

平時は ruleset の bypass を空にする。緊急時だけマージの例外が必要なら、対象 branch と省略を許す検査専用の ruleset に、独立して管理する GitHub App を `For pull requests only` で登録する。来歴検証など省略できない条件は別の ruleset や配備ゲートに残す。bypass 権限を持つ App の鍵は、変更側や runner へ渡さない。[GitHub の bypass 設定](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository)

GitHub App の実行を承認する仕組みで、例外を PR・commit・検査・期限にひも付け、使用した承認は再利用できないようにする。期限を過ぎた要求は拒否し、使った事実を承認者と当番に通知する。申請、承認、使用、失効は変更者や実行者が消せない保存先に記録する。静的な bypass リストにはこの期限や一回限りの制約を任せない。

Environment の必須承認を使えない契約や、変更に使う資格情報だけで GitHub 側の保護を変更できる構成では、独立した配備基盤で承認を強制する。一人で開発する場合も、開発端末に残る資格情報だけで承認できないよう、別端末の承認などをゲート側で強制する。

## 開発端末と AI に、本番を変更できる資格情報を渡さない

開発者の平時の権限は、開発環境の操作と、本番で必要な運用メタデータの参照に限る。本番の配備は保護されたジョブへ移行し、既存のクラウド鍵・署名鍵・配備用 PAT は発行元で失効させる。人が保守で昇格する条件は [人の管理権限](identity.md#人の平時の権限を絞り昇格に承認と期限を付ける) で定める。

AI は別ユーザーや使い捨て環境で動かし、ホストの CLI 認証キャッシュ、SSH agent、トークンを持つ環境変数、本番を操作できる MCP やツールを引き継がせない。開発者の IDE や端末に AI を組み込むと、開発者のアカウントが持つ資格情報を AI が使える場合がある。まず AI には変更の提案と PR の作成までを許し、配備は承認済みの入力を受け取るジョブだけに任せる。

## 依存の版を固定し、インストールスクリプトは必要な版だけ許可する

外部 Action は、審査した実行 commit に固定する。方式は [選ぶ入口](../../select-security-controls/SKILL.md#困りごとから選ぶ) の「審査した Action の版だけを実行したい」を参照する。直接固定する場合は `uses` に完全な commit SHA を指定する。ロックを使う場合は workflow と `actions.lock` を同じ変更で審査する。二次取得する実行物も、版と出所をレビューする。

依存の新規解決では、公開からの最低待機時間の初期値を **3日** にする。情報が集まる時間と更新の遅れを見て調整する。公開中の重大な弱点の修正版は、責任者が対象と版・理由・期限を記録して承認し、その版だけを待機より先に取り込める。

uv は `[tool.uv]` の `exclude-newer = "3 days"`、npm 12 は `min-release-age=3` で新規解決を制限する。CI でレビュー済み lockfile を使う。npm の待機は既存の lockfile にある版を自動で止めない。取り込む時点でも待機を求めるなら、保護された更新経路で固定版と公開時刻を照合する。[uv の exclude-newer](https://docs.astral.sh/uv/reference/settings/#exclude-newer)

npm の依存スクリプトが不要なら `npm ci --ignore-scripts` で抑止する。必要なら、対応する npm 12 で `strict-allow-scripts=true` と `package.json` の `"allowScripts": {"@example/receipt-render@1.2.3": true}` を使い、直接・間接依存の許可を取得元と版に絞る。未承認の依存スクリプトがあるとインストールを拒否する構成でも、`--ignore-scripts` を併用するとインストールが成功し得る。旧版の挙動や `file:` 依存も、実際の取得経路で判定する。[npm の版別スクリプト承認](https://docs.npmjs.com/cli/v12/commands/npm-approve-scripts/)

## 出荷後に重大な弱点が分かったら、該当版の公開を止める

稼働版、SBOM、公開記録の対応を残す。後から重大な弱点が判明したときは、配布先から該当版を特定して公開を止め、修正版と固定版の差し替えを案内する。依存・公開条件・秘密の混入を繰り返し見る場合は、[検査の自動化](../../automate-security-checks/SKILL.md)に対象と期待値を渡す。CI で AI を動かす場合の権限は [AI の実行](ai-execution.md#外部-pr-を見る-ai-には差分だけを読み取り専用で渡す)で決める。
