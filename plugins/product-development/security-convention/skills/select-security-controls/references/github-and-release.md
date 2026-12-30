# GitHub とリリースの防御

**契約と公開範囲で強制できる所を確かめ、足りない分を外部の CI や配備基盤で補う。** 各節は、選び方、選択肢の比較、最小の設定、効いていない時の順に並ぶ。

確認日 2026-12-30。入れる前に、公式で提供状況・版・料金を確かめる。本資料の確認では、以下の設定例を実行していない。

## 契約によって使える防御が分からない

GitHub.com で、必要な保護を契約や所有者の違いで取りこぼすことを防ぐ。表の「―」は、その公開範囲と契約では機能を利用できないことを示す。

| 機能・料金 | public（個人・組織） | 個人 private Free | 個人 private Pro | 組織 private Free | 組織 private Team | 組織 private Enterprise Cloud |
|---|---|---|---|---|---|---|
| 基本料金（米ドル） | Free は US$0 | US$0 | 公表時 US$4／月¹ | US$0 | US$4／ユーザー・月 | US$21／ユーザー・月 |
| 依存一覧と警告・更新 PR（Dependency graph、[Dependabot](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependabot-alerts)） | 可 | 可 | 可 | 可 | 可 | 可 |
| コード解析（CodeQL）・依存差分の審査（Dependency Review）。[Code Security](https://github.com/security/plans) は US$30／active committer・月 | 可 | ― | ― | ― | Code Security を追加 | Code Security を追加 |
| 秘密検知（Secret scanning）・push 受理前の阻止（Push protection）。[Secret Protection](https://github.com/security/plans) は US$19／active committer・月 | 対応形式で可 | ― | ― | ― | Secret Protection を追加 | Secret Protection を追加 |
| ブランチ・タグの [ruleset](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)、ブランチ保護、必須チェック、CODEOWNERS | 可 | ― | 可 | ― | 可 | 可 |
| [組織共通の ruleset](https://docs.github.com/en/organizations/managing-organization-settings/creating-rulesets-for-repositories-in-your-organization)／[組織指定の必須 workflow](https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#require-workflows-to-pass-before-merging) | 組織 Team 以上／組織 Enterprise Cloud | ― | ― | ― | 可／― | 可／可 |
| マージ先との組み合わせを再検査する [merge queue](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue) | 組織所有で可 | ― | ― | ― | ― | 可 |
| Actions の実行ポリシーと [workflow lockfile](https://github.blog/changelog/2026-10-28-github-actions-workflow-lockfiles-are-generally-available/) | 可 | 可 | lockfile の提供は要確認² | 可 | 可 | 可 |
| [Release のタグ・添付資産の固定](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/establish-provenance-and-integrity/prevent-release-changes) | 可 | 可 | 可 | 可 | 可 | 可 |
| 配備環境（[Environment](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)）の対象 ref 制限・secrets／配備の必須承認 | 可／可 | ― | 可／― | ― | 可／― | 可／可 |
| ビルド来歴証明（[Artifact attestations](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/use-artifact-attestations)） | 可 | ― | ― | ― | ― | 可 |
| 非公開の脆弱性報告・[repository security advisory](https://docs.github.com/en/code-security/concepts/vulnerability-reporting-and-management/repository-security-advisories) | 可 | ― | ― | ― | ― | ― |
| Actions の月間計算利用枠（米ドル相当） | 標準 GitHub-hosted runner は無償 | US$12 | US$18 | US$12 | US$18 | US$300 |

¹ 個人 Pro は2020年4月14日の公式告知で月 US$4。確認日現在の公開料金表で Pro の現行額は確認できていない。Team・Enterprise Cloud と追加製品、Actions の金額は 2026-12-30 の公示額。Actions の枠は金額換算で、超過時の標準 Linux 2-core x64 は US$0.006／分。runner ごとに単価が変わる。[GitHub 料金](https://github.com/pricing)・[Pro の公式告知](https://github.blog/changelog/2020-04-14-private-repositories-with-unlimited-collaborators-available-to-all-github-accounts-and-changes-to-github-paid-plans/)・[利用枠](https://docs.github.com/en/billing/reference/product-usage-included)・[runner 単価](https://docs.github.com/en/billing/reference/actions-runner-pricing)

² Workflow lockfile の一般提供告知には Free・Team・Enterprise Cloud が記載されている。個人 Pro の記載は確認できていない。[一般提供告知](https://github.blog/changelog/2026-10-28-github-actions-workflow-lockfiles-are-generally-available/)

追加製品の active committer は、対象 repository に直近90日以内に push されたコミットの作者。追加製品は組織 Team・Enterprise Cloud の基本料金とは別にかかる。public の無償機能は範囲が限られ、独自パターンや有効性確認は利用条件が異なる。[追加製品の提供条件](https://docs.github.com/en/get-started/learning-about-github/about-github-advanced-security)・[機能別料金](https://github.com/security/plans)・[課金対象](https://docs.github.com/en/billing/concepts/product-billing/github-advanced-security)

**選び方**

- public で GitHub 内に結果を集めたい、または対象の組織 private で追加製品を使えるなら、必要な機能を個別に有効にする。
- Code Security を買わない private なら、Dependabot alerts を残し、Semgrep CE または Opengrep と OSV-Scanner の PR 差分検査を組み合わせる。
- Secret Protection を買わない private なら、Betterleaks を送信前と PR・定期 CI に置く。Code Security と Secret Protection をどちらも買わない場合は上の依存・コード検査と組み合わせる。
- Team 以上の組織 private または個人 Pro なら、安定したジョブ名と発行元を必須チェックに指定する。Free private では CI 結果を人のマージ判断に使う。サーバー側で拒否する要件があるなら契約を選び直す。[Rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)
- Dependabot の定期通知と OSV の PR 差分は補い合う。同じ規則で同じコードを走査する Semgrep CE と Opengrep の常時実行は重なる。

**迷ったら**　所有者と公開範囲を確認し、対象の変更を拒否する工程を、マージ時と push 受理前から一つ選ぶ。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| GitHub の組み込み機能と対象の追加製品 | コードと依存の所見を GitHub に集め、対応する秘密の push を受理前に止める。 | 対応外の言語・依存・秘密形式。 | 契約、アラート対応、例外管理。[GitHub の提供区分](https://docs.github.com/en/get-started/learning-about-github/about-github-advanced-security) |
| Dependabot ＋ Semgrep CE または Opengrep ＋ OSV-Scanner | 既存依存を GitHub で監視し、コードを規則で解析し、PR で増えた既知の脆弱な依存を検出する。 | CodeQL 固有の解析、GitHub 上の code scanning アラート、Dependency Review と同じライセンス判定。 | 規則、DB の鮮度、CI、レポートのアクセス制限。[Dependabot](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependabot-alerts)・[OSV-Scanner の Action](https://google.github.io/osv-scanner/github-action/) |
| Betterleaks（Git 履歴・ファイルの秘密検知）をローカルと CI で実行 | 送信前の候補と、PR や履歴、渡した生成物に含まれる候補を検出する。 | ローカル検査を通らない push の受理。PR の必須チェックが止めるのはマージ。 | 対象 ref、独自形式、検出結果のマスク、検出時の失効。[Betterleaks](https://github.com/betterleaks/betterleaks)・[GitHub の Push protection](https://docs.github.com/en/code-security/concepts/secret-security/push-protection) |

**最小の設定**

- 組み込み機能は `CodeQL analysis → Default setup`、Dependency Review（停止条件は [依存差分の審査の「最小の設定」](code-and-dependencies.md#脆弱な依存を入れたくない出荷済みの影響も知りたい) を参照）、`Secret scanning` と repository の `Push protection` を有効にする。[CodeQL の設定](https://docs.github.com/en/code-security/how-tos/find-and-fix-code-vulnerabilities/configure-code-scanning/configure-code-scanning)・[Dependency Review の設定](https://github.com/actions/dependency-review-action)・[Push protection の設定](https://docs.github.com/en/code-security/how-tos/secure-your-secrets/prevent-future-leaks/enable-push-protection)
- 追加契約なしのコード・依存検査は [コード解析の設定](code-and-dependencies.md#危険なコードや自社で禁止した実装を-pr-で見つけたい)と [対象から検査を選ぶ](../../automate-security-checks/SKILL.md#対象から検査を選ぶ)を使う。OSV の GitHub Action で code scanning を使えない場合は `upload-sarif: false` とし、CI 結果を使う。[OSV-Scanner の Action](https://google.github.io/osv-scanner/github-action/)
- Betterleaks は [対象から検査を選ぶ](../../automate-security-checks/SKILL.md#対象から検査を選ぶ)を使う。

**効いていない時**　Free private で CI が失敗しても GitHub はマージを強制拒否しない。SARIF を出力できても、private の取り込みには対象契約が要る。[必須チェックの提供区分](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)・[SARIF の取り込み条件](https://docs.github.com/en/code-security/how-tos/find-and-fix-code-vulnerabilities/integrate-with-existing-tools/upload-sarif-file)

**乗り換え**　Gitleaks はセキュリティ修正のみ。既存の検出範囲を維持できるなら継続し、機能追加が必要なら Betterleaks へ移行する。[Gitleaks の保守方針](https://github.com/gitleaks/gitleaks)

## 未審査の変更をマージさせたくない

**選び方**

- 新設や複数の規則を重ねるなら branch ruleset。既存の branch protection が同じ ref、チェックの発行元、管理者も拘束するなら維持できる。両方で同じ規則を設定すると管理が重なる。
- 必須検査の定義は、別管理の repository を使う組織 ruleset か、審査済みの定義で結果を発行する外部 CI で固定する。
- 変更できる人と独立した確認が必要なパスには CODEOWNERS を加える。ファイルの所有者によるレビューと機械の必須チェックは補い合う。
- マージが集中し、PR 単体の成功では足りないなら merge queue を加える。個人 private は Pro、組織 private は Team 以上がブランチの強制保護の前提。

**迷ったら**　デフォルトブランチを対象に、必須チェックの名前・発行元と、そのチェックの定義を変更できる人を決める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| Branch ruleset ＋必須チェック | 対象 ref への直接更新や、レビュー・チェック未通過のマージを拒否する。 | 名前と発行元が同じチェックの定義が変わった場合。 | 対象 ref、発行元、bypass 権限の管理。[利用可能なルール](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets) |
| Branch protection（既存のブランチ保護） | 一致するブランチへの更新を PR・レビュー・チェックで制限する。 | パターンから外れた ref。複数ルールが一致しても適用は一つ。 | パターンの優先順位と管理者への適用設定。[ブランチ保護](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches) |
| CODEOWNERS ＋必須レビュー | workflow、公開スクリプト、依存設定などに所有者の承認を求める。 | 所有者自身が承認した不備、指定外のパス。 | 所有者の権限、交代、承認待ち。[CODEOWNERS](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners) |
| Merge queue（マージ待ち変更の再検査） | 最新のマージ先と先行 PR を含めた状態で必須チェックをやり直す。 | CI が確認していない性質や、再検査対象外のチェック。 | 待ち時間、`merge_group` の CI 対応。public は組織所有、組織 private は Enterprise Cloud。[Merge queue](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue) |

**最小の設定**

- Branch ruleset と CODEOWNERS は [強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」、必須チェックは [検査結果で変更を止める](../../automate-security-checks/SKILL.md#検査結果で変更を止める)を使う。
- 既存 branch protection は `Require status checks to pass before merging` と `Do not allow bypassing the above settings` を有効にする。[ブランチ保護](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches)
- Merge queue は `Require merge queue` を有効にし、必須 workflow に `on: [pull_request, merge_group]` を指定する。[Merge queue と CI](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue#configuring-continuous-integration-ci-workflows-for-merge-queues)

**効いていない時**　bypass が広い、必須チェックが別の commit を判定する、マージ候補の変更で検査定義を緩められる場合は保護が抜ける。Code scanning の標準マージ保護は merge queue のグループや default setup が解析する Dependabot PR に適用されない。[マージ保護の適用外](https://docs.github.com/en/code-security/concepts/code-scanning/merge-protection)

## 外部 PR に書き込み・公開権限を渡したくない

未審査のコードを実行するジョブが、書き込み資格情報にアクセスしたり、公開ジョブの信頼済み入力に影響を与えたりすることを防ぐ。

**選び方**

- 外部コードを実行するなら PR と公開を分離する。許可イベントが明確なら Actions policy を重ねる。GitHub が既定遮断の対象とする public repository でも `pull_request_target` の既定遮断に頼らず、private では明示設定する。[既定の遮断範囲](https://github.blog/changelog/2026-12-02-github-actions-will-block-pull-request-target-by-default-in-affected-public-repo/)
- セキュリティ設定の誤りに zizmor、式と型の誤りに actionlint を使う。両 CLI は public/private とも実行でき、同じ構文診断だけを必須にする部分は重なる。

**迷ったら**　公開権限のあるジョブを一つ選び、その入力に外部 PR のコード・キャッシュ・成果物が入らない構成から決める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| PR・ビルド・公開のイベントと権限を分離 | PR が公開用 token・secrets を使う経路を断つ。 | PR ジョブが共有キャッシュや成果物を介して公開ジョブの入力に影響すること。 | 別ジョブ、使い捨て runner、成果物 ID と digest の管理。[Actions の安全な利用](https://docs.github.com/en/actions/reference/security/secure-use) |
| Actions policy（実行イベントと主体の許可リスト） | 許可していないイベントや actor からの起動を拒否する。 | 許したジョブの内部で使う権限やデータ。 | 必要なイベント、bot、適用先の管理。[Workflow 実行ポリシー](https://docs.github.com/en/actions/how-tos/administer/control-workflow-execution) |
| zizmor（workflow のセキュリティ静的解析） | 過大権限や未信頼入力の扱いなど、規則化できる危険を見つける。 | 実行時の実効権限は判定できず、オフラインでは API が必要な規則を評価できない。 | 規則、例外、検査対象の管理。[zizmor の使い方](https://docs.zizmor.sh/usage/) |
| actionlint（workflow の構文・型検査） | 式や型、Action の入力などの誤りを見つける。 | 誰にどの権限を与えてよいか。 | 対象 Action と CI の保守。[actionlint](https://github.com/rhysd/actionlint) |

**最小の設定**

- ジョブ権限・キャッシュ・成果物は [強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」を使う。private で fork CI を許す例は `run_workflows_from_fork_pull_requests: true`、`send_write_tokens_to_workflows: false`、`send_secrets_and_variables: false`、`require_approval_for_fork_pr_workflows: true`。[Fork PR の設定](https://docs.github.com/en/rest/actions/permissions)
- Actions policy は `Restrict events` に使用するイベントだけを登録する。PR 検査と保護 ref からのビルドだけなら `pull_request` と `push`。merge queue を使うなら `merge_group` も加える。[Workflow 実行ポリシー](https://docs.github.com/en/actions/how-tos/administer/control-workflow-execution)
- zizmor は [対象から検査を選ぶ](../../automate-security-checks/SKILL.md#対象から検査を選ぶ)の「zizmor の指定」を使う。actionlint は workflow のある checkout で `actionlint` を実行する。[actionlint の使い方](https://github.com/rhysd/actionlint/blob/main/docs/usage.md)

**効いていない時**　fork 実行の承認だけではコードを信頼できない。PR の入力を公開ジョブで実行する、または未審査 PR を永続 runner で実行すると、ジョブ間の分離が崩れる。[Actions の安全な利用](https://docs.github.com/en/actions/reference/security/secure-use)

## 審査した Action の版だけを実行したい

タグの移動や意図しない依存の更新で、CI が未審査のコードを実行することを防ぐ。

**選び方**

- 完全 SHA のみを認める検査を使う、または呼び出し先が lockfile に対応できないなら、Action の参照を完全な commit SHA に固定する。
- public/private とも、タグ表記を残しながら対応する推移依存まで固定したいなら lockfile。Dependabot は対応する更新 PR に lockfile の変更も含める。既に Renovate で Actions の更新を担うなら、同じ対象の PR を二つの bot に作らせなくてよい。[GitHub の一般提供告知](https://github.blog/changelog/2026-10-28-github-actions-workflow-lockfiles-are-generally-available/)・[Renovate の更新対象](https://docs.renovatebot.com/modules/manager/github-actions/)
- 移行中は、lockfile を導入していない workflow を SHA 強制で保護し、導入済みの workflow を lockfile で保護する。移行済みの同じ Action に完全 SHA の文字列を重ねても、その commit の固定は重複する。再利用 workflow の呼び出しは両方式で別途完全 SHA に固定し、lockfile 強制時は呼び出し先にも lockfile を求める。[実行時の判定](https://docs.github.com/en/actions/how-tos/administer/control-workflow-execution#require-lockfile)

**迷ったら**　Action の参照を完全な commit SHA に固定し、lockfile を採る前に検査と再利用 workflow の対応を確認する。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| 完全な commit SHA ＋ GitHub の SHA 強制 | 直接参照する外部 Action の commit を固定し、未固定の Action を実行時に拒否できる。 | 再利用 workflow の参照や Action 内部の取得物。 | 完全 SHA と配布元を確認し、更新 PR を審査する。[SHA 固定](https://docs.github.com/en/actions/reference/security/secure-use)・[実行設定](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository) |
| Workflow dependency lockfile（実行 commit の固定表） | 利用登録した workflow の step の Action と対応する推移依存を記録した commit に固定する。2026-10-28 に一般提供。[提供告知](https://github.blog/changelog/2026-10-28-github-actions-workflow-lockfiles-are-generally-available/) | job レベルの再利用 workflow の参照、シェルから取得するバイナリやコンテナ。 | lockfile と workflow の変更審査、呼び出し先 repository の対応。[固定の範囲](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles) |

**最小の設定**

- 完全な commit SHA による固定は [強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」と [対象から検査を選ぶ](../../automate-security-checks/SKILL.md#対象から検査を選ぶ)の「参照の固定」を使う。利用できる階層で `Require actions to be pinned to a full-length commit SHA` を有効にする。[Actions 実行設定](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository)
- Lockfile は `gh actions-lock` で生成し、同じ「参照の固定」に従って整合性と配布元を確認する。対象を導入してから Actions policy の `Require lockfile` を `Active` にする。[生成](https://docs.github.com/en/actions/how-tos/secure-your-work/lock-workflow-dependencies)・[強制](https://docs.github.com/en/actions/how-tos/administer/enforce-workflow-lockfiles)

**効いていない時**　lockfile の対象外に実行物がある、更新 PR の固定先を審査しない場合は保護が届かない。完全 SHA の文字列だけを判定する既存の検査は、ロック済みタグも拒否する。[対象から検査を選ぶ](../../automate-security-checks/SKILL.md#対象から検査を選ぶ) の「参照の固定」の検査は両方式の整合性を確認し、再利用 workflow、ローカル Action、コンテナ参照を検査不能とする。

## CI の外向き通信を絞りたい

署名・公開ジョブが、許可していない宛先へコードや資格情報を送ることを防ぐ。

**選び方**

- 対応する GitHub-hosted runner で通信先を知りたいなら Harden-Runner の監査から始める。必要先が定まったら遮断へ進める。
- GitHub の Linux プレビューが使え、ポリシーが読み込まれたことを確認できるなら Native Egress Firewall も候補。runner が制御を変えられない強制境界が必須なら、独立管理するネットワーク制御を選ぶ。
- 宛先制限と公開用の資格情報の最小権限は補い合う。同じ経路・宛先を制限する二つの仕組みは重なる。

**迷ったら**　署名・公開ジョブ一つの必要な宛先を洗い出す。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| StepSecurity Harden-Runner（runner の通信監視・制限） | 対応 runner で宛先を記録し、許可リスト外を遮断する。 | 許可済み宛先の用途や、runner 内の制御を変えられる主体。 | 宛先更新。GitHub-hosted の public は Community で US$0、private または self-hosted は Enterprise、US$16／contributing developer・月（2026-12-30）。[対応 runner](https://github.com/step-security/harden-runner)・[料金](https://www.stepsecurity.io/pricing) |
| GitHub Actions Native Egress Firewall（runner 外の通信制御） | Linux の technical preview で通信ログとファイルによる許可リスト強制を提供する。 | ポリシーが読み込まれていない実行での送信や、許可済み宛先への送信は遮断できない。 | 対象 runner、TLS 互換性、プレビューの変更。正式料金と公開範囲別の条件は未確認。[Early Access](https://github.com/github-early-access/actions-native-egress-firewall#file-based-enforcement) |
| 専用の使い捨て runner ＋外部ネットワーク制御 | runner と独立した境界で許可外を既定拒否する。 | 許可した経路で扱うデータの内容。 | runner、通信ポリシー、プロキシ、稼働費。public/private とも信頼済みジョブに限定する。[Self-hosted runner の安全性](https://docs.github.com/en/actions/reference/security/secure-use#hardening-for-self-hosted-runners)・[Kubernetes の NetworkPolicy](https://kubernetes.io/docs/concepts/services-networking/network-policies/) |

**最小の設定**

- Harden-Runner は検証済み完全 SHA を最初の step に指定し、`egress-policy: audit` から `egress-policy: block` と `allowed-endpoints`（必要な `host:port`）へ変更する。[設定](https://github.com/step-security/harden-runner)
- Native Egress Firewall は `runs-on: ubuntu-24.04-firewall` と `contents: read`。`.github/egress-firewall.yaml` で `mode: log` から `mode: enforce` に切り替え、`allow` に必要なホストを登録する。[設定](https://github.com/github-early-access/actions-native-egress-firewall#file-based-enforcement)
- 対応する CNI がある Kubernetes の例では、公開用 runner を選ぶ `NetworkPolicy` に `policyTypes: [Egress]`、`egress` に必要な DNS と専用プロキシへの接続だけを許す。プロキシ側で許可先を絞る。[NetworkPolicy の適用条件](https://kubernetes.io/docs/concepts/services-networking/network-policies/)

**効いていない時**　監査のみ、ポリシー未読込、許可先が広すぎる場合は送信が通る。NetworkPolicy は許可が加算されるため、同じ Pod に当たる他の egress ルールも確認する。[GitHub プレビューの制約](https://github.com/github-early-access/actions-native-egress-firewall#file-based-enforcement)・[NetworkPolicy の合成](https://kubernetes.io/docs/concepts/services-networking/network-policies/)

## パッケージや Release の公開に固定鍵を使いたくない

**選び方**

- public/private とも外部の公開先が対応するなら OIDC。GitHub の同一 repository だけなら `GITHUB_TOKEN`、対象が複数なら GitHub App を使う。
- 外部公開と GitHub 内の更新には、それぞれ違う宛先の token が補い合う。同じ repository の同じ操作だけに `GITHUB_TOKEN` と App を両方置く必要はない。

**迷ったら**　公開先を一つ選び、固定鍵で担っている操作を短命資格情報へ移行できるかを確認する。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| OIDC／Trusted Publishing（公開先が受理する短命資格情報） | 登録済みの repository・workflow など、条件を満たすジョブだけに公開用の資格情報を発行する。 | 信頼条件が広すぎる場合や、承認済みジョブ自身の侵害。 | 公開先の対応可否と、発行元・audience・主体の制約。[GitHub OIDC](https://docs.github.com/en/actions/reference/security/oidc)・[PyPI Trusted Publishing](https://docs.pypi.org/trusted-publishers/adding-a-publisher/) |
| `GITHUB_TOKEN`（ジョブ用の短命 GitHub token） | 一つの repository に対し、ジョブに与えた権限で操作する。 | 他 repository にまたがる操作。 | ジョブごとの最小権限、公開先のアクセス設定。[GitHub token](https://docs.github.com/en/actions/concepts/security/github_token) |
| GitHub App の installation token（設置先限定の短命 token） | 選んだ repository と権限に複数 repository の自動化を絞る。 | App の発行に使う資格情報の侵害。 | App の設置先、権限と秘密鍵の管理。[Installation token](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-an-installation-access-token-for-a-github-app) |

**最小の設定**

- OIDC は [強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」にある「公開先には短命の資格情報を優先する」の設定を使う。
- 同一 repository の GitHub Release 作成ジョブは `permissions: {contents: write}` をジョブ単位で付与する。[権限の指定](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions)・[Release API の必要権限](https://docs.github.com/en/rest/releases/releases#create-a-release)
- GitHub App は対象 repository だけにインストールする。Release 作成の例では発行時に `repositories` を対象名の配列、`permissions` を `{"contents":"write"}` に絞る。[Installation token](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-an-installation-access-token-for-a-github-app)

**効いていない時**　短命の資格情報でも、信頼する repository・ref・Environment の範囲が広いと、不要なジョブに発行される。切替後に旧鍵が有効なら、発行元で失効するまで露出が残る。[OIDC の主体条件](https://docs.github.com/en/actions/reference/security/oidc)・[旧鍵の削除](https://docs.pypi.org/trusted-publishers/using-a-publisher/)

## クラウドへの配備権限を CI の一部に絞りたい

**選び方**　AWS は IAM ロール、Google Cloud は Workload Identity Federation を選ぶ。private の契約などで GitHub に必要な承認を強制できないときは、配備基盤に配置権限を置く。同じ構成でも、アプリの配置と IaC の適用で実行主体を分ける。

**迷ったら**　本番のアプリ一つを対象に、固定鍵を短命の配備権限へ移行する。

| 選択肢 | 強制すること | 限界 | 引き受けるもの |
|---|---|---|---|
| AWS IAM の OIDC 信頼ポリシー | repository、ref、Environment を条件に、指定ロールを借りられるジョブを絞る | 同じ条件で動く未承認の workflow は、workflow の信頼条件や承認で別途止める | IAM ロール、信頼条件の管理。[AWS の OIDC 条件キー](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_iam-condition-keys.html) |
| Google Cloud Workload Identity Federation | provider の条件とサービスアカウントの割当で同じ絞り込みを行う | provider の条件と IAM の割当を広げると、同じ pool の意図しない主体にも届きうる | pool、provider、サービスアカウントの管理。[Google Cloud の設定](https://docs.cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines) |
| 配備基盤の実行 ID | CI には成果物を渡す権限を与え、配置の権限は配備基盤に置く | 基盤の承認と設定を変更できる権限は別に絞る | 配備側での承認と来歴照合。[CodePipeline の承認](https://docs.aws.amazon.com/codepipeline/latest/userguide/approvals.html) |

**最小の設定**　[強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」から「AWS と Google Cloud の配備用 OIDC」を読む。

**効いていない時**　別の repository、ref、Environment からも発行されるか、配備用 ID で IAM やパイプライン設定を変えられるなら、ジョブを分けても権限は分かれていない。

## 人が承認した成果物だけを配備したい

未承認の run・commit・digest が本番への配備権限を得ることを防ぐ。

**選び方**

- GitHub 内で配備し、対象契約があるなら Environment。個人 Pro と組織 Team の private でも配備 ref は制限できるが、必須承認が必要なら配備基盤の承認を選べる。
- 一つの配備で短命資格情報の発行と人の承認を組み合わせると補い合う。同じ配備を同じ人が二か所で承認するなら重なる。

**迷ったら**　実際に配備権限を渡す場所を一つ選び、そこで承認を必須にする。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| GitHub Environment の必須レビュー | 対象ジョブを承認まで待たせ、配備対象 ref を絞る。 | Environment を経由しない配備や、承認者が照合していない成果物。 | 承認と bypass の管理。public は Free でも可、private の必須承認は Enterprise Cloud。[Environment](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) |
| 配備基盤の手動承認（例として AWS CodePipeline） | 配備基盤で承認前の配備を拒否する。 | 基盤を通らない別の資格情報による配備。 | 基盤の運用、承認者の IAM、成果物の受け渡し。public/private の GitHub プランとは独立。[CodePipeline の承認](https://docs.aws.amazon.com/codepipeline/latest/userguide/approvals.html) |

**最小の設定**

- Environment は [強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」を使う。必須レビュアーを複数登録しても、GitHub の承認はそのうち一人で成立する。[配備保護ルール](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments#required-reviewers)
- CodePipeline の例は配備直前のアクションに `category: Approval`、`owner: AWS`、`provider: Manual`。配備ロールはそのパイプラインだけに渡す。[承認アクションの設定](https://docs.aws.amazon.com/codepipeline/latest/userguide/approvals-action-add.html)

**効いていない時**　承認を通らない経路にも配備ロールが渡る場合、または承認対象の run・commit・digest と配備物が結び付いていない場合は空振りする。[GitHub の配備保護](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments)・[SLSA の成果物検証](https://slsa.dev/spec/v1.2/verifying-artifacts)

## 緊急の変更を期限付きで通したい

緊急時は通常の配備経路で、承認した変更の必要な例外だけを開く。

**選び方**　例外がマージに必要なときだけ PR 限定 bypass を使う。配備の承認は Environment で強制できるならそこで行い、契約上使えないか、変更側から承認を変更できるときは配備基盤に置く。期限付き昇格だけでは配備の対象コミットを制限できないため、配備側で対象を照合する。

**迷ったら**　通常の配備権限を保ち、例外の承認と使用期限の判定をパイプラインの外から渡す。

| 選択肢 | どこで止めるか | 限界 | 引き受けるもの |
|---|---|---|---|
| Branch ruleset の PR 限定 bypass | 指定した主体だけが PR で対象 ruleset の例外を使う | 設定だけでは commit 単位の承認や期限を強制できない | 別管理の App と、例外を制御する仕組み。Branch ruleset の PR 限定 bypass は public では Free、private では Pro・Team・Enterprise Cloud で使える。[ruleset の提供条件](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)・[bypass の設定](https://docs.github.com/en/rest/repos/rules) |
| Environment の必須レビュー | 対象の配備ジョブを承認まで待たせる | マージの例外や期限は別に管理する | 承認者と当番。private の必須レビューは Enterprise Cloud。[配備保護ルール](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments#required-reviewers) |
| 配備基盤の承認と期限付き昇格 | 配備基盤で例外の対象と終了を制御し、必要な作業だけに権限を渡す | 通常経路と同じ来歴照合や通知を配備基盤に用意する | 別基盤の保守と承認。例として Cloud PAM は期限付きの管理権限を付与できる。[Google Cloud PAM](https://docs.cloud.google.com/iam/docs/pam-overview) |

**最小の設定**　[強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」から「緊急の変更は、一件ずつ承認し期限で止める」を読み、[変更と配備の監視](../../automate-security-checks/SKILL.md#変更と配備の監視)で緊急時の例外を使用したときの通知を設定する。

**効いていない時**　変更者だけで承認できる、期限や使用後も通る、変更者以外に通知が届かない、変更者が記録を消せる場合は緊急の経路として使わない。

## 成果物が承認済みのビルドから来たと確かめたい

差し替えられた成果物や、別のビルドが発行した同名の成果物を配備することを防ぐ。

**選び方**

- GitHub 内でビルドし、利用側も GitHub の来歴を検証できるなら Artifact attestations。組織 Team private や GitHub 外の OCI を扱うなら Cosign が候補。署名者情報を公開できない private では、管理鍵か非公開署名基盤を使う。
- GitHub Release を配るなら immutable releases と利用側の来歴検証が補い合う。同じ成果物で同じ発行元を二重に証明するだけなら重なる。

**迷ったら**　配備やインストールの直前で、不一致の成果物を拒否する場所を一つ決める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| GitHub Artifact attestations（ビルド来歴の証明） | 成果物の digest と repository・署名 workflow・ref・ソースの commit の一致を利用側で検証する。 | 承認した workflow の侵害や成果物の欠陥。 | public は公開透明性ログ、Enterprise Cloud の private は透明性ログなしの GitHub の非公開 Sigstore。[来歴モデル](https://docs.github.com/en/actions/concepts/security/artifact-attestations) |
| Cosign（OCI 成果物の署名と証明） | イメージ digest と承認済みの署名者を照合する。来歴が必要なら attestation の条件も照合する。 | 署名だけではビルド手順や依存の内容は分からない。 | public/private とも利用可。公開 keyless の署名者情報の公開範囲、または管理鍵の保守。[署名](https://docs.sigstore.dev/cosign/signing/overview/)・[検証](https://docs.sigstore.dev/cosign/verifying/verify/) |
| Immutable releases（GitHub Release の公開後の固定） | 有効化後に公開した Release の添付資産とタグを差し替えから守る。 | 期待したビルドが資産を作ったか。 | public/private とも公開前に資産を揃え、訂正は新しい Release を出す。[GitHub の設定](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/establish-provenance-and-integrity/prevent-release-changes)・[Release の固定](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases) |

**最小の設定**

- GitHub の証明は固定した `actions/attest` に実際に出荷するファイルを `subject-path` で渡す。証明を発行するジョブに `contents: read`、`attestations: write`、`id-token: write`。利用側は信頼設定から値を取り、`gh attestation verify "$ARTIFACT" --repo "$REPO" --signer-workflow "$WORKFLOW" --source-ref "$REF" --source-digest "$APPROVED_COMMIT"` で配備直前に検証し、失敗時に拒否する。`WORKFLOW` は署名する `OWNER/REPO/.github/workflows/WORKFLOW.yml`、`REF` は承認した ref、`APPROVED_COMMIT` は承認記録にあるビルド対象 commit の完全 SHA を指定する。ビルドと証明の発行はその commit を起点にし、稼働先には検証した digest を渡す。[発行](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/use-artifact-attestations)・[検証](https://cli.github.com/manual/gh_attestation_verify)
- Cosign の keyless 署名は `cosign verify --certificate-identity "$SIGNER" --certificate-oidc-issuer https://token.actions.githubusercontent.com "$IMAGE_DIGEST_REF"`。管理鍵なら `cosign verify --key "$PUBLIC_KEY" "$IMAGE_DIGEST_REF"`。来歴は `cosign verify-attestation --type slsaprovenance` に同じ信頼条件を付け、証明の内容を照合する。[Cosign の検証](https://docs.sigstore.dev/cosign/verifying/verify/)・[Attestation の検証](https://docs.sigstore.dev/cosign/verifying/attestation/)
- Immutable releases は `Release immutability` を有効にし、draft に全資産を揃えてから公開する。[設定](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/establish-provenance-and-integrity/prevent-release-changes)

**効いていない時**　証明を発行するだけ、同じ digest を利用側で照合しない、または期待する workflow や commit を成果物から受け取る構成では拒否できない。[SLSA の検証](https://slsa.dev/spec/v1.2/verifying-artifacts)

## 複数 repository で防御の設定漏れを見つけたい

新規 repository、適用漏れ、継承やライセンスの違いで、必要な設定が外れたままになることを防ぐ。

**選び方**

- 多数の repository に共通設定を配るなら組織の機能、既に Terraform で管理しているなら同じ管理経路を使う。同じ設定の適用主体を二つ置くと競合する。
- public/private を問わず、期待する実効値の確認には読み取り API が補完になる。private は継承元と追加製品の適用状態も確かめる。

**迷ったら**　デフォルトブランチ一つの保護条件を定義し、実効 ruleset を照合する。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| 組織の security configuration・ruleset（設定の一括適用） | 既存・新規 repository に設定を配り、対象のルールを強制する。 | 未割当、ライセンス不足、実行結果の未着は別途確認が要る。 | 組織 ruleset は Team 以上。追加製品の適用は契約に従う。[Security configurations](https://docs.github.com/en/rest/code-security/configurations)・[組織 ruleset](https://docs.github.com/en/organizations/managing-organization-settings/creating-rulesets-for-repositories-in-your-organization) |
| 読み取り API の結果と期待値を照合 | ref に当たるルール、組織からの継承、未設定・未取得を区別できる。 | 設定どおりに各 CI が実行されたか。 | 読み取り対象、必要な権限、ページング、欠測の扱い。[Rules API](https://docs.github.com/en/rest/repos/rules)・[Actions policies API](https://docs.github.com/en/rest/actions/policies) |
| Terraform の GitHub provider（GitHub 設定のコード管理） | 管理下の設定を宣言し、plan で変更と差分を見つける。 | provider 未対応項目や Terraform の管理外にある設定。 | state の保護、import、設定の持ち主。[GitHub provider](https://registry.terraform.io/providers/integrations/github/latest/docs)・[Terraform plan](https://developer.hashicorp.com/terraform/cli/commands/plan) |

**最小の設定**

- 組織の security configuration は対象機能を指定し `enforcement: enforced`、新規 private 向けは `default_for_new_repos: private_and_internal`。既存 repository は別途割り当てる。組織 ruleset は対象 repository とデフォルトブランチを指定し `Active`。[設定 API](https://docs.github.com/en/rest/code-security/configurations)・[組織 ruleset](https://docs.github.com/en/organizations/managing-organization-settings/creating-rulesets-for-repositories-in-your-organization)
- API は `gh api "repos/$OWNER/$REPO/rules/branches/$BRANCH"` と `gh api --paginate "repos/$OWNER/$REPO/rulesets?includes_parents=true&per_page=100"`。`BRANCH` は URL エンコード済みの名前とし、Actions policy・Environment・検査結果は必要な項目を追加で取る。[Rules API](https://docs.github.com/en/rest/repos/rules)
- Terraform の例は `integrations/github` の `github_repository_ruleset` に既存の対象と規則を反映し、`terraform plan -lock=false -detailed-exitcode` で確認する。`0` は差分なし、`2` は差分あり、`1` はエラー。[ruleset リソース](https://registry.terraform.io/providers/integrations/github/latest/docs/resources/repository_ruleset)・[plan の終了値](https://developer.hashicorp.com/terraform/cli/commands/plan#detailed-exitcode)

**効いていない時**　権限不足の応答やページの取りこぼしを「設定済み」に数えると漏れる。新規への既定設定だけでは、既存 repository に設定が付かない。[設定 API](https://docs.github.com/en/rest/code-security/configurations)・[REST のページング](https://docs.github.com/en/rest/using-the-rest-api/using-pagination-in-the-rest-api)

**乗り換え**　新規 repository 用の旧組織 API フィールド `*_enabled_for_new_repositories` は security configurations に移行する。[廃止告知](https://github.blog/changelog/2026-03-24-upcoming-deprecation-of-security-related-organization-api-fields/)

## 保護設定や配備権限の変化に気づきたい

保護設定の変更、bypass の使用、鍵や runner の追加を、変更した主体と別の場所で観測する。

**選び方**　使える契約なら監査ログを外部へ保存する。private で API やストリーミングが使えないときは、購読できる webhook と定期照合を組み合わせる。bypass の記録が取れなければ、例外を承認する側で bypass の使用を記録することを必須にし、検知できない操作は未確認として残す。

**迷ったら**　本番と、そこに配備する repository を一組選び、保護設定・bypass・鍵・runner の四つについて通知の根拠を示す。

| 選択肢 | 観測できるもの | 限界 | 引き受けるもの |
|---|---|---|---|
| GitHub の組織監査ログと Rule Insights | 保護設定の変更、runner 登録、記録される bypass の操作と時刻 | 組織監査ログ API と enterprise のログストリーミングは Enterprise Cloud。Rule Insights の画面は Team と Enterprise Cloud | 対象イベント、保持と通知の管理。[組織監査ログ](https://docs.github.com/en/enterprise-cloud@latest/organizations/keeping-your-organization-secure/managing-security-settings-for-your-organization/reviewing-the-audit-log-for-your-organization)・[Rule Insights](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/managing-rulesets-for-a-repository) |
| Webhook | `repository_ruleset` の作成・更新・削除と、`deploy_key` の追加・削除を受け取る | そのイベントに含まれない操作や配送漏れ | 署名検証、欠落検知、再配送。[Webhook のイベント](https://docs.github.com/en/webhooks/webhook-events-and-payloads) |
| 許可設定との定期照合 | 保護設定、鍵、runner の実状態を許可一覧と比較する | 取得間隔の間に追加と削除が済んだ場合の履歴 | 読み取り専用の収集、基準と対象の保守。[Rules API](https://docs.github.com/en/rest/repos/rules)・[Runner API](https://docs.github.com/en/rest/actions/self-hosted-runners) |

**最小の設定**　[変更と配備の監視](../../automate-security-checks/SKILL.md#変更と配備の監視)の収集と照合を使う。

**効いていない時**　設定の差分がゼロでも、監査ログや webhook の欠落中に何が起きたかは分からない。最後に取れた時刻と取得できなかった対象を返す。

## CI・署名・配備の鍵が奪われた後に復旧したい

発行済み資格情報を失効させ、信用できない成果物を配備先から除く。

**選び方**　新規発行と既発行の利用を先に止める。侵害期間やビルドの記録を絞れなければ、最後に信頼を確かめた時点から対象を取り直す。以前の版を使う場合も、その版と検証に使う信頼設定の両方を確認する。

**迷ったら**　今本番にある成果物一つを選び、digest から build run と承認 commit、署名者、配置先をたどれるか調べる。

| 選択肢 | 対応できるもの | 前提 | 引き受けるもの |
|---|---|---|---|
| 発行の停止、セッションの失効、利用先の拒否 | CI・レジストリ・署名・配置に使われた資格情報を止める | 利用先までたどり、個別失効できない token も拒否できる | 正常な処理も止まる時間 |
| 成果物の隔離と配備の拒否 | 最後に信頼を確認できた時点以降の対象 digest・署名を受け入れない | ビルド、レジストリ、配備先の記録がつながる | 使えない版の特定と配布停止 |
| 別の runner と新しい資格情報による再ビルド | 承認したソースと依存から来歴を再発行し、対象版を入れ替える | ソース、workflow、依存、署名基盤の信頼を取り戻している | 再審査、再ビルド、置換の時間 |

**最小の設定**　[確かめたいことから選ぶ](../../assess-security-controls/SKILL.md#確かめたいことから選ぶ)の「CI・署名・配備の鍵を失った時に備えたい」から、失効の確認と再構築の演習を設定する。

**効いていない時**　鍵を交換した後も古いセッションや署名が受け入れられるか、影響した digest が稼働先で照合できない場合は復旧を完了としない。

## 人の GitHub アカウントを乗っ取りから守りたい

盗まれたパスワードや長命の個人 token で、コードや配備設定が変更されることを防ぐ。

**選び方**

- public/private を問わず、個人は passkey と独立した復旧手段、組織は 2FA 必須化を選べる。組織アクセスに耐フィッシング要件を強制するなら、Enterprise Cloud の SSO と IdP ポリシーを検討する。
- 対話ログインの保護と PAT の制限は補い合う。IdP と GitHub の双方で同じ利用者に同じ認証強度を要求する部分は重なる。

**迷ったら**　管理者一人の passkey と、端末を失った場合に使える予備認証手段を確認する。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| Passkey ＋組織の 2FA 必須化 | passkey はフィッシングに強いログイン手段。組織設定は要件を満たさない利用者のアクセスを制限する。 | 組織の secure 2FA 設定は TOTP なども許容する。 | 独立した予備手段、復旧コード、外部協力者の準備。[Passkey](https://docs.github.com/en/authentication/authenticating-with-a-passkey/managing-your-passkeys)・[組織 2FA](https://docs.github.com/en/organizations/keeping-your-organization-secure/managing-two-factor-authentication-for-your-organization/requiring-two-factor-authentication-in-your-organization) |
| 組織 IdP の SAML SSO（組織のログインと失効を集中管理） | IdP が要求する認証条件で組織へのアクセスを制御する。 | GitHub の個人アカウント全体の認証と復旧。 | Enterprise Cloud、IdP 側の強制・管理者の復旧手順。[SAML SSO](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-saml-single-sign-on-for-your-organization/enabling-and-testing-saml-single-sign-on-for-your-organization) |
| 組織 PAT ポリシー（個人 access token の制限） | 広範囲の classic PAT や、審査・寿命の条件に合わない token による組織へのアクセスを制限する。 | token 自体の失効や、組織外での利用。 | 承認、期限、影響を受ける既存の自動化の管理。[PAT ポリシー](https://docs.github.com/en/organizations/managing-programmatic-access-to-your-organization/setting-a-personal-access-token-policy-for-your-organization) |

**最小の設定**

- アカウントの `Password and authentication → Passkeys` に追加。組織は `Require two-factor authentication` と `Only allow secure two-factor methods` を有効にする。[Passkey](https://docs.github.com/en/authentication/authenticating-with-a-passkey/managing-your-passkeys)・[組織 2FA](https://docs.github.com/en/organizations/keeping-your-organization-secure/managing-two-factor-authentication-for-your-organization/requiring-two-factor-authentication-in-your-organization)
- 組織の `SAML single sign-on` を有効化・テストし、`Require SAML SSO authentication` を有効にする。IdP 側で対象グループに耐フィッシング認証を要求する。[SAML SSO の設定](https://docs.github.com/en/enterprise-cloud@latest/organizations/managing-saml-single-sign-on-for-your-organization/enabling-and-testing-saml-single-sign-on-for-your-organization)
- `Personal access tokens` で classic は `Restrict access`、fine-grained は `Require administrator approval`。最大寿命の初期値を30日とし、必要な操作に合わせて調整する。[PAT ポリシー](https://docs.github.com/en/organizations/managing-programmatic-access-to-your-organization/setting-a-personal-access-token-policy-for-your-organization)

**効いていない時**　組織にアクセスする外部協力者の準備、アカウントの復旧、ユーザー token がある自動化を見落とすと、設定が届かない経路やアクセス不能が残る。[2FA 必須化の準備](https://docs.github.com/en/organizations/keeping-your-organization-secure/managing-two-factor-authentication-for-your-organization/preparing-to-require-two-factor-authentication-in-your-organization)

## 脆弱性を非公開で受け付けたい

修正前の脆弱性が公開 Issue に出ることや、報告が担当者に届かないことを防ぐ。

**選び方**

- public OSS で GitHub を窓口にするなら Private vulnerability reporting。個人・組織の private は利用できないため、報告者に届く非公開窓口を用意する。
- `SECURITY.md` の案内と非公開の受付は補い合う。同じ報告者向けに同じ受付を二つ開けると、通知と対応の管理が重なる。

**迷ったら**　主窓口と担当者一人を決め、報告者がどこから連絡するかを明記する。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| GitHub Private vulnerability reporting（public 向けの非公開報告フォーム） | 報告を非公開で受け取り、repository security advisory の下書きで修正・公開を調整できる。 | GitHub の外に寄せられた報告、担当者が受信していない通知。 | 受付権限、通知、返答、公開の担当。[非公開報告](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/configure-for-a-repository)・[Advisory](https://docs.github.com/en/code-security/concepts/vulnerability-reporting-and-management/repository-security-advisories) |
| アクセス制限した報告窓口（専用の受信箱やチケット） | private の社内・許可済みの報告者から非公開で受け付ける。 | 窓口のアクセス権を持たない人の報告。 | 閲覧権限、当番、添付や記録の保管。[GitHub の Security policy](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/add-security-policy) |

**最小の設定**

- public は `Private vulnerability reporting → Enable`。`SECURITY.md` に対応バージョン、非公開の連絡経路、初回応答の目安を書く。[GitHub の設定](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/configure-for-a-repository)
- private は専用窓口の閲覧者を対応担当に限定し、`SECURITY.md` に連絡先と利用できる報告者を記載する。[Security policy の設定](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/add-security-policy)

**効いていない時**　報告を閲覧できる人が通知を受け取らない場合や、案内されたユーザーに窓口へのアクセス権がない場合は、フォームを用意しても対応につながらない。[報告通知の設定](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/configure-for-a-repository)
