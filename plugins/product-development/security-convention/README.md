# security-convention

**セキュリティの困りごとごとに、GitHub の設定・道具・設計手法を比較し、自分たちの公開範囲、予算、実行環境に合うものを選んで設定できる plugin です。** [コンセプト](コンセプト.md)

| 困りごと | 比べられるもの | 選択を変える条件 |
|---|---|---|
| 秘密を GitHub や配布物に残したくない | GitHub push protection、Betterleaks | push の受理前に止めるか、履歴・生成物まで調べるか |
| 危険なコードを PR で見つけたい | CodeQL、Semgrep CE／Code、Opengrep | 関数・ファイルをまたいで追うか、自社の規則を動かすか、private の利用条件を満たすか |
| 別テナントのデータを返したくない | API の認可、PostgreSQL RLS、共通認可サービス | 許可を決める操作、DB を読む経路、サービス間で権限を共有するか |

## 頼めること

| 頼む言葉 | 入口 | 得られるもの |
|---|---|---|
| 「private でコード解析する選択肢を比べて」 | [select-security-controls](skills/select-security-controls/SKILL.md) | 候補の対象・限界・負担、条件別のおすすめ、最小設定 |
| 「外部 PR から公開用の資格情報を守る構成にして」 | [configure-security-controls](skills/configure-security-controls/SKILL.md) | 強制する場所と権限境界、設定差分、適用を確認した範囲 |
| 「今の DB で誰が他社の行を読めるか点検して」 | [assess-security-controls](skills/assess-security-controls/SKILL.md) | 実効権限と期待値の差、証拠、未確認の対象 |
| 「秘密の混入を毎回の PR で止めて」 | [automate-security-checks](skills/automate-security-checks/SKILL.md) | 必須チェック、違反と検査不能の判定、停止と通知 |

比較だけでも頼めます。「比べて入れて」は `select-security-controls` に頼むと、比較から、選んだ構成の設定または検査の自動化まで一度の依頼で進みます。表の private は、非公開の repository を指します。「この repository に足りない守りは？」なら、今ある守りと候補を全話題で照らし合わせます。

## 困りごとと選択肢

[選ぶ入口](skills/select-security-controls/SKILL.md#困りごとから選ぶ) から、条件別の比較と設定に進めます。

| 困りごと | 選択肢の例 |
|---|---|
| 危険なコードや、自社で禁止した実装を PR で見つけたい | CodeQL、Semgrep CE／Code、Opengrep |
| 秘密を push・履歴・配布物に残したくない | GitHub Secret scanning／Push protection、Betterleaks、Gitleaks |
| 脆弱な依存を入れたくない、出荷済みの影響も知りたい | Dependabot alerts／security updates、Dependency Review、OSV-Scanner、govulncheck、Trivy／Syft＋Grype |
| 依存の更新 PR を回したい | Dependabot version updates、Renovate |
| 依存の取得・実行を制限したい | npm、pnpm、uv、Socket Firewall |
| 契約によって使える防御が分からない | GitHub Code Security、GitHub Secret Protection、Dependabot とローカル検査 |
| 未審査の変更をマージさせたくない | branch ruleset、branch protection、CODEOWNERS、merge queue |
| 外部 PR に書き込み・公開権限を渡したくない | ジョブの権限分離、Actions policy、zizmor、actionlint |
| 審査した Action の版だけを実行したい | 完全 SHA と SHA 固定の強制、workflow lockfile と Require lockfile |
| CI の外向き通信を絞りたい | StepSecurity Harden-Runner、GitHub Actions Native Egress Firewall、専用 runner と外部通信制御 |
| パッケージや Release の公開に固定鍵を使いたくない | OIDC／Trusted Publishing、`GITHUB_TOKEN`、GitHub App |
| クラウドへの配備権限を CI の一部に絞りたい | AWS IAM OIDC、Google Cloud Workload Identity Federation、配備基盤の実行 ID |
| 人が承認した成果物だけを配備したい | GitHub Environment の必須レビュー、配備基盤の手動承認 |
| 緊急の変更を期限付きで通したい | ruleset の PR 限定 bypass、Environment の必須レビュー、配備基盤の承認と期限付き昇格 |
| 成果物が承認済みのビルドから来たと確かめたい | GitHub artifact attestations、Cosign、Immutable releases |
| 複数 repository で防御の設定漏れを見つけたい | 組織の security configurations／rulesets、読み取り API、Terraform の GitHub provider |
| 保護設定や配備権限の変化に気づきたい | 組織監査ログと Rule Insights、webhook、設定の定期照合 |
| CI・署名・配備の鍵が奪われた後に復旧したい | 資格情報の失効、成果物の隔離、再ビルドと置換 |
| 人の GitHub アカウントを乗っ取りから守りたい | passkey と組織 2FA、組織 IdP の SAML SSO、組織 PAT ポリシー |
| 脆弱性を非公開で受け付けたい | GitHub private vulnerability reporting、アクセス制限した報告窓口 |
| ログインとアカウント復旧を守りたい | Auth0 などのマネージド IdP、組織 IdP、Keycloak などの自己管理 IdP |
| ブラウザや API のトークンを持ち出されても影響を抑えたい | BFF とサーバー側セッション、DPoP、OAuth mTLS |
| 別テナントのデータを返したり変更したりしたくない | アプリの認可と権限行列、PostgreSQL RLS、OpenFGA などの共通認可サービス |
| DB の接続・権限・SQL・行を守りたい | 接続元の制限と TLS、ロールとスキーマの権限、SQL のパラメーター化、PostgreSQL RLS |
| ブラウザで意図しないコードを実行させたくない | strict CSP、Trusted Types、SRI |
| Cookie を伴う書き込みを勝手に実行させたくない | Origin・Fetch Metadata の検証、CSRF トークン、SameSite Cookie |
| 実際の応答が仕様と守りの設定に合うか知りたい | 権限行列の統合テスト、Playwright、Schemathesis、ZAP の受動検査 |
| 危険なインフラ設定を適用・放置したくない | Checkov、Trivy misconfiguration、Conftest／Rego、Prowler CLI、クラウドの構成監視 |
| IaC の plan・apply・state の権限を分けたい | 静的検査・隔離環境、plan 専用 ID、別承認の apply 専用 ID |
| コンテナに不要なものを入れず、危険な Pod を起動させたくない | Docker Hardened Images、Distroless、Pod Security Admission、ValidatingAdmissionPolicy、Kyverno |
| AI でコードのセキュリティを審査したい | Claude Code／Codex の差分レビュー、Copilot／Claude Code Review、GitHub AI Scan、Claude Security／Codex Security、Autofix |
| 製品の AI に承認した操作だけをさせたい | 読み取り専用ツール、実行時の再認可と一回限りの承認、用途別の隔離と通信制限 |
| CI の AI が読めるものと実行できることを絞りたい | 読み取り専用の差分レビュー、使い捨ての隔離環境、結果生成と反映の権限分離 |
| 開発端末と AI から本番へ届く権限を減らしたい | 保護された配備ジョブ、短命セッションと期限付き昇格、AI 専用の環境と ID |
| どんな守りや検証が抜けているか知りたい | 脅威モデリング、OWASP ASVS、権限行列と状態遷移テスト |
| 侵害や資格情報の悪用に気づき、停止・復旧したい | 監査イベントと通知、Falco、囮の資格情報、短命 ID とマネージド回転 |

製品が提供する AI、製品の CI で起動する AI、開発端末とそこで動く AI から本番へ届く資格情報と権限を扱います。OS、端末の更新、MDM など開発端末全体の設定は端末の管理者が持ちます。

## ほかの plugin と組み合わせる

この plugin は、採用した守りをどの設定で強制し、どの証拠で確かめるかを扱います。

| plugin | 受け取るもの | 渡すもの | 無いとき |
|---|---|---|---|
| [security-design](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/security-design/README.md) | 許さない損失、判断を飛ばしたり守りを書き換えたりできる主体、奪われたときの影響範囲と強制・観測条件 | 候補と適用条件、組み込んだ守り、実効設定と設計の食い違い | 損失と許す操作を依頼と実設定から取る |
| [development-core](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/development-core/README.md) | 変更の正しさを判定する条件、配置を止める段、日々の検査と結果を受け取る条件 | 守りを強制する設定、検査範囲、違反と検査不能の結果 | 導入先の CI の責任者に停止条件を確認する |
| [operations](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/operations/README.md) | 設定と実際の結果が食い違った本番の一件 | 守りを強制する設定と、その実効性を点検する記録 | 配置後の記録を本番の担当者に確かめる |
| [go-convention](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/go-convention/README.md)、[react-convention](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/react-convention/README.md) | 言語固有の実装と検査が覆う範囲 | 言語・成果物を横断した候補、既存検査で覆えない対象 | 既存の言語別 CI と成果物を照合する |
| [technical-design](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/technical-design/README.md) | 構成と実効権限、Terraform の適用を止める検査 | plan の検査で覆えない実環境の構成、適用後に必要な証拠 | 実設定を読み、証拠を取得できない構成は未確認にする |

## 導入

[導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、plugin 名に `security-convention` を指定する。Claude Code と Codex で四つの公開 skill を使える。
