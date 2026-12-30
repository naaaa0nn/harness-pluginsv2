---
name: select-security-controls
description: セキュリティの困りごとごとに選択肢を比べ、条件別のおすすめと最小設定を返す。「private でコード解析する選択肢を比べて」「GitHub の設定で何ができる？」「この repository に足りない守りは？」「比べて入れて」と頼まれたときに使う。
---

# select-security-controls

**利用条件ごとに、選ぶ設定・ツール・設計手法と、対策が届かない範囲を示す。**

## 頼まれ方で、返すものを決める

| 頼まれ方 | 進め方と返すもの |
|---|---|
| 比較だけ | 条件別の推奨と最小設定まで返す |
| 「比べて入れて」 | 利用者が候補を選んでから、同じ依頼で組み込む。選択を委ねられた場合は、条件に合う案と理由を示して進む。 |
| 「足りない守りは？」 | 困りごとの表の全項目で **「既存の対策とその適用範囲」と「候補と追加で覆える範囲」の二列** を並べる。対象外と未確認には理由を添える。 |

導入まで頼まれたら、エージェントは同じ依頼の中で、採用案、対象、設定値、残る未確認事項を引き継いで作業を続ける。構成の変更は [configure-security-controls](../configure-security-controls/SKILL.md)、必須チェックや定期検査は [automate-security-checks](../automate-security-checks/SKILL.md) の手順で進める。採用済みの対策の点検を頼まれたら、エージェントは対象と期待値を使い、[assess-security-controls](../assess-security-controls/SKILL.md) の手順で点検する。

## 条件をそろえて比べる

1. コード、CI、配布物、提供された設定と検査結果から、既存の対策と適用範囲を調べる。言語や IaC 固有の検査も含める。
2. 止めたい時点、そこで検査できる対象、外部送信できるデータを確認する。repository の public／private、所有者、GitHub の契約も見る。結論を変える条件が未確認なら、その条件が未確認であることを明記して、条件別に候補を出す。
3. [困りごとの表](#困りごとから選ぶ)から資料を読み、防げること、見逃す範囲、費用と運用負担を比べる。時点・対象・強制する主体が異なる組み合わせと、同じ証拠が得られる組み合わせを示す。
4. 導入前に公式資料で提供条件・版・設定・料金を確認する。最小設定に加え、公式資料を確認した日を添える。実効設定や検査結果を確認できなかった範囲を明記する。

## 困りごとから選ぶ

表と資料の確認日は 2026-12-30。

### コード・秘密・依存

| 困りごとと読む節 | 選択肢 |
|---|---|
| [危険なコードや、自社で禁止した実装を PR で見つけたい](references/code-and-dependencies.md#危険なコードや自社で禁止した実装を-pr-で見つけたい) | CodeQL、Semgrep CE／Code、Opengrep |
| [秘密を push・履歴・配布物に残したくない](references/code-and-dependencies.md#秘密を-push履歴配布物に残したくない) | GitHub Secret scanning／Push protection、Betterleaks、Gitleaks |
| [脆弱な依存を入れたくない、出荷済みの影響も知りたい](references/code-and-dependencies.md#脆弱な依存を入れたくない出荷済みの影響も知りたい) | Dependabot alerts／security updates、Dependency Review、OSV-Scanner、govulncheck、Trivy／Syft＋Grype |
| [依存の更新 PR を回したい](references/code-and-dependencies.md#依存の更新-pr-を回したい) | Dependabot version updates、Renovate |
| [依存の取得・実行を制限したい](references/code-and-dependencies.md#依存の取得実行を制限したい) | npm、pnpm、uv、Socket Firewall |

### PR と CI

| 困りごとと読む節 | 選択肢 |
|---|---|
| [契約によって使える防御が分からない](references/github-and-release.md#契約によって使える防御が分からない) | GitHub Code Security、GitHub Secret Protection、Dependabot とローカル検査 |
| [未審査の変更をマージさせたくない](references/github-and-release.md#未審査の変更をマージさせたくない) | branch ruleset、branch protection、CODEOWNERS、merge queue |
| [外部 PR に書き込み・公開権限を渡したくない](references/github-and-release.md#外部-pr-に書き込み公開権限を渡したくない) | ジョブの権限分離、Actions policy、zizmor、actionlint |
| [審査した Action の版だけを実行したい](references/github-and-release.md#審査した-action-の版だけを実行したい) | 完全 SHA と SHA 固定の強制、workflow lockfile と Require lockfile |
| [CI の外向き通信を絞りたい](references/github-and-release.md#ci-の外向き通信を絞りたい) | StepSecurity Harden-Runner、GitHub Actions Native Egress Firewall、専用 runner と外部通信制御 |

### 公開と配備

| 困りごとと読む節 | 選択肢 |
|---|---|
| [パッケージや Release の公開に固定鍵を使いたくない](references/github-and-release.md#パッケージや-release-の公開に固定鍵を使いたくない) | OIDC／Trusted Publishing、`GITHUB_TOKEN`、GitHub App |
| [クラウドへの配備権限を CI の一部に絞りたい](references/github-and-release.md#クラウドへの配備権限を-ci-の一部に絞りたい) | AWS IAM OIDC、Google Cloud Workload Identity Federation、配備基盤の実行 ID |
| [人が承認した成果物だけを配備したい](references/github-and-release.md#人が承認した成果物だけを配備したい) | GitHub Environment の必須レビュー、配備基盤の手動承認 |
| [緊急の変更を期限付きで通したい](references/github-and-release.md#緊急の変更を期限付きで通したい) | ruleset の PR 限定 bypass、Environment の必須レビュー、配備基盤の承認と期限付き昇格 |
| [成果物が承認済みのビルドから来たと確かめたい](references/github-and-release.md#成果物が承認済みのビルドから来たと確かめたい) | GitHub artifact attestations、Cosign、Immutable releases |
| [CI・署名・配備の鍵が奪われた後に復旧したい](references/github-and-release.md#ci署名配備の鍵が奪われた後に復旧したい) | 資格情報の失効、成果物の隔離、再ビルドと置換 |

### GitHub の管理と報告の受付

| 困りごとと読む節 | 選択肢 |
|---|---|
| [複数 repository で防御の設定漏れを見つけたい](references/github-and-release.md#複数-repository-で防御の設定漏れを見つけたい) | 組織の security configurations／rulesets、読み取り API、Terraform の GitHub provider |
| [保護設定や配備権限の変化に気づきたい](references/github-and-release.md#保護設定や配備権限の変化に気づきたい) | 組織監査ログと Rule Insights、webhook、設定の定期照合 |
| [人の GitHub アカウントを乗っ取りから守りたい](references/github-and-release.md#人の-github-アカウントを乗っ取りから守りたい) | passkey と組織 2FA、組織 IdP の SAML SSO、組織 PAT ポリシー |
| [脆弱性を非公開で受け付けたい](references/github-and-release.md#脆弱性を非公開で受け付けたい) | GitHub private vulnerability reporting、アクセス制限した報告窓口 |

### アプリとデータ

| 困りごとと読む節 | 選択肢 |
|---|---|
| [ログインとアカウント復旧を守りたい](references/application-and-data.md#ログインとアカウント復旧を守りたい) | Auth0 などのマネージド IdP、組織 IdP、Keycloak などの自己管理 IdP |
| [ブラウザや API のトークンを持ち出されても影響を抑えたい](references/application-and-data.md#ブラウザや-api-のトークンを持ち出されても影響を抑えたい) | BFF とサーバー側セッション、DPoP、OAuth mTLS |
| [別テナントのデータを返したり変更したりしたくない](references/application-and-data.md#別テナントのデータを返したり変更したりしたくない) | アプリの認可と権限行列、PostgreSQL RLS、OpenFGA などの共通認可サービス |
| [DB の接続・権限・SQL・行を守りたい](references/application-and-data.md#db-の接続権限sql行を守りたい) | 接続元の制限と TLS、ロールとスキーマの権限、SQL のパラメーター化、PostgreSQL RLS |
| [ブラウザで意図しないコードを実行させたくない](references/application-and-data.md#ブラウザで意図しないコードを実行させたくない) | strict CSP、Trusted Types、SRI |
| [Cookie を伴う書き込みを勝手に実行させたくない](references/application-and-data.md#cookie-を伴う書き込みを勝手に実行させたくない) | Origin・Fetch Metadata の検証、CSRF トークン、SameSite Cookie |
| [実際の応答が仕様と守りの設定に合うか知りたい](references/application-and-data.md#実際の応答が仕様と守りの設定に合うか知りたい) | 権限行列の統合テスト、Playwright、Schemathesis、ZAP の受動検査 |

### インフラ

| 困りごとと読む節 | 選択肢 |
|---|---|
| [危険なインフラ設定を適用・放置したくない](references/infrastructure-and-ai.md#危険なインフラ設定を適用放置したくない) | Checkov、Trivy misconfiguration、Conftest／Rego、Prowler CLI、クラウドの構成監視 |
| [IaC の plan・apply・state の権限を分けたい](references/infrastructure-and-ai.md#iac-の-planapplystate-の権限を分けたい) | 静的検査・隔離環境、plan 専用 ID、別承認の apply 専用 ID |
| [コンテナに不要なものを入れず、危険な Pod を起動させたくない](references/infrastructure-and-ai.md#コンテナに不要なものを入れず危険な-pod-を起動させたくない) | Docker Hardened Images、Distroless、Pod Security Admission、ValidatingAdmissionPolicy、Kyverno |

### AI と開発端末

| 困りごとと読む節 | 選択肢 |
|---|---|
| [AI でコードのセキュリティを審査したい](references/infrastructure-and-ai.md#ai-でコードのセキュリティを審査したい) | Claude Code／Codex の差分レビュー、Copilot／Claude Code Review、GitHub AI Scan、Claude Security／Codex Security、Autofix |
| [製品の AI に承認した操作だけをさせたい](references/infrastructure-and-ai.md#製品の-ai-に承認した操作だけをさせたい) | 読み取り専用ツール、実行時の再認可と一回限りの承認、用途別の隔離と通信制限 |
| [CI の AI が読めるものと実行できることを絞りたい](references/infrastructure-and-ai.md#ci-の-ai-が読めるものと実行できることを絞りたい) | 読み取り専用の差分レビュー、使い捨ての隔離環境、結果生成と反映の権限分離 |
| [開発端末と AI から本番へ届く権限を減らしたい](references/infrastructure-and-ai.md#開発端末と-ai-から本番へ届く権限を減らしたい) | 保護された配備ジョブ、短命セッションと期限付き昇格、AI 専用の環境と ID |

### 守りの抜けと侵害への備え

| 困りごとと読む節 | 選択肢 |
|---|---|
| [どんな守りや検証が抜けているか知りたい](references/infrastructure-and-ai.md#どんな守りや検証が抜けているか知りたい) | 脅威モデリング、OWASP ASVS、権限行列と状態遷移テスト |
| [侵害や資格情報の悪用に気づき、停止・復旧したい](references/infrastructure-and-ai.md#侵害や資格情報の悪用に気づき停止復旧したい) | 監査イベントと通知、Falco、囮の資格情報、短命 ID とマネージドのローテーション |
