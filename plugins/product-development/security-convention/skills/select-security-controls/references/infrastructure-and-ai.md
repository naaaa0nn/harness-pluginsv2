# インフラと AI のセキュリティ対策

**事前の検査、権限の分離、検知を、互いの見逃す範囲を補うように組み合わせる。** 各節は、選び方、選択肢の比較、最小の設定、効いていない時の順に並ぶ。

確認日 2026-12-30。入れる前に、公式で提供状況・版・料金を確かめる。設定例は実行していない。

## 危険なインフラ設定を適用・放置したくない

予定していない公開や権限付与を止め、手動変更や Terraform の管理外で生じた違反に気づく。

**選び方**

- Terraform plan に出る値を判定したいなら Checkov。イメージと構成ファイルを同じツールで検査したいなら Trivy。
- 組織固有のルールを共有したいなら Conftest。
- 適用後を複数クラウドで調べたいなら Prowler。単一クラウドの構成監視で必要な資産とルールを覆えるなら、そのサービスを使う。
- 適用前と適用後の検査は補完する。Checkov と Trivy で同じ設定を同じ規則で調べる分や、Prowler とクラウドの構成監視で同じ資産と規則を評価する分は重なる。

**迷ったら**　次回の Terraform plan を Checkov で調べる。既存の適用前ゲートが同じ対象と条件を確認していれば、その結果を使う。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **Checkov**（IaC の安全規則を検査する CLI） | Terraform plan の JSON から、ルールに反する公開設定などを見つける | 適用後の手動変更。plan の時点で値が未確定の項目 | 機密を含み得る plan の保管と例外の管理。[plan 検査](https://www.checkov.io/7.Scan%20Examples/Terraform%20Plan%20Scanning.html)・[Terraform の JSON 出力](https://developer.hashicorp.com/terraform/cli/commands/show) |
| **Trivy misconfiguration**（Trivy の構成検査） | Terraform ソースや Kubernetes マニフェストの既知の設定不備 | 適用後の資産の実効設定 | CI に渡す対象とルールの管理。[構成検査](https://trivy.dev/docs/latest/scanner/misconfiguration/) |
| **Conftest／Rego**（独自ポリシーを構造化データに適用する CLI と規則言語） | 許可リージョンなどの社内ルールに反する plan | 規則に書いていない違反や、plan の外で作られた資産 | 規則とテストの保守。[CLI オプション](https://www.conftest.dev/options/) |
| **Prowler CLI**（クラウドの実資産を調べる監査ツール） | 対応する資産の設定不備。Terraform の管理外も調べられる | 取得できないアカウント・リージョンの状態や未対応資産 | 監査専用ロール、資産の一覧との照合、定期実行。[CLI](https://docs.prowler.com/getting-started/basic-usage/prowler-cli) |
| **クラウドの構成監視**（例 AWS Config） | 構成監視サービスが記録するクラウド資産を継続評価し、ルールに反する状態を検知する | 記録していない資産や、対象外のクラウド | 記録と評価の対象、通知先、利用量の管理。[S3 の公開読み取りを検知するルール](https://docs.aws.amazon.com/config/latest/developerguide/s3-bucket-public-read-prohibited.html) |

**最小の設定**

- Checkov は `checkov -f /example/plan.json --framework terraform_plan`。plan の JSON は機密として扱い、public/private を問わず公開ログや共有成果物に載せない。
- Trivy は `trivy config --exit-code 1 /example/iac`。
- Conftest は `conftest test --policy /example/policy --fail-on-warn /example/plan.json`。規則は信頼済みの版から渡す。
- Prowler は AWS の例なら `prowler aws --profile security-audit -f ap-northeast-1`。監査専用プロファイルを使い、対象リージョンを資産の一覧と照合する。
- AWS Config は対象の S3 バケットを記録し、マネージドルール `S3_BUCKET_PUBLIC_READ_PROHIBITED` を選ぶ。
- CI で適用を止める場合は、違反と未実行・取得失敗を区別する。[検査結果で変更を止める](../../automate-security-checks/SKILL.md#検査結果で変更を止める)

**効いていない時**　Checkov の `--soft-fail` は所見があっても成功終了にする。入力ゼロ、未確定値、実資産の取得エラーは未確認として扱う。

**乗り換え**　単体 tfsec の Terraform 検査は Trivy の構成検査に移行する。[tfsec の移行案内](https://github.com/aquasecurity/tfsec)

## IaC の plan・apply・state の権限を分けたい

レビュー前の IaC に本番の権限を渡さず、適用前に実環境を踏まえた差分を確かめる。

**選び方**　レビュー前は静的検査か隔離環境の plan を選ぶ。実環境との差分が必要になった段で審査済みの plan を実行し、apply は別の承認と ID で実行する。

**迷ったら**　web 上の PR に出す検査結果は静的検査までにし、本番 state は保護された plan と apply に限る。

| 選択肢 | 見えるもの | 限界 | 引き受けるもの |
|---|---|---|---|
| 静的検査、隔離環境の plan | コードの不備、合成環境での差分 | 実環境の値や drift | 隔離環境と合成データの管理 |
| 審査後の plan 専用 ID | 実環境と state を読んだ差分 | 参照権限でも機密に触れる | state、保存した plan、必要な lock の制限。[Terraform の機密データ](https://developer.hashicorp.com/terraform/language/manage-sensitive-data) |
| 別承認の apply 専用 ID | 承認した差分を適用し対象の state を更新する | 適用権限が強いため、パイプラインの外で設定を保護する必要がある | 承認待ち、state 更新と plan の対応管理 |

**最小の設定**　[強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」から「IaC の plan と apply は、別の ID と承認で動かす」を読む。

**効いていない時**　レビュー前の runner が state を読める、plan 用の ID が apply できる、保存した plan の差し替えが検知できない場合は分離できていない。

## コンテナに不要なものを入れず、危険な Pod を起動させたくない

実行に不要なパッケージを減らし、特権や承認外のイメージを持つ Pod の起動を拒否する。

**選び方**

- 使う言語向けの強化済みランタイムを選びたいなら DHI。静的バイナリなどに必要な実行環境だけを載せたいなら Distroless。
- 特権などを標準規則で止めたいなら Pod Security Admission。独自条件を加えるなら ValidatingAdmissionPolicy、署名や証明まで確認するなら Kyverno。
- 基底イメージと Pod の受け入れ制御は補完する。同じ用途の基底イメージを選ぶとき、DHI と Distroless は代替関係にある。Pod の受け入れ制御では、`restricted` の規則を別のポリシーでも実装すると同じ条件を二重に判定する。
- public/private を問わず、DHI Community の取得にはレジストリ認証が要る。外部 fork の PR に取得資格情報を渡せない場合は、資格情報を要しない基底か、信頼済みジョブでの取得を選ぶ。署名検証では検証側からもイメージと署名を取得できるようにする。

**迷ったら**　Pod を配備する namespace 一つで、拒否したい権限を Pod Security Admission の `restricted` に照らす。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **Docker Hardened Images（DHI）**（用途別の強化済み基底イメージ） | 実行用の最小イメージで不要なパッケージを減らす | アプリや追加した依存の弱点 | 対応ランタイムの選定、digest の更新、デバッグ方法。[DHI の使い方](https://docs.docker.com/dhi/how-to/use/) |
| **Distroless**（シェルやパッケージマネージャーを省いた基底イメージ） | 持ち込む実行時パッケージを減らす | アプリ自体の弱点や、配備時に付く権限 | アプリの依存に合う基底と、別のデバッグ手段。[Distroless のイメージ一覧](https://github.com/GoogleContainerTools/distroless) |
| **Pod Security Admission**（Kubernetes 組み込みの Pod 受け入れ制御） | `restricted` で特権 Pod などを拒否する | イメージの署名や既存 Pod の違反の是正 | namespace の適用範囲と例外の管理。[namespace のラベル](https://kubernetes.io/docs/tasks/configure-pod-container/enforce-standards-namespace-labels/) |
| **ValidatingAdmissionPolicy**（Kubernetes 組み込みの式による受け入れ制御） | 許可するレジストリなど、CEL で表せる独自条件に反する要求を拒否する | 外部の署名や証明の妥当性 | 式、対象リソース、ポリシーを有効にする Binding の保守。[ポリシーと Binding](https://kubernetes.io/docs/reference/access-authn-authz/validating-admission-policy/) |
| **Kyverno**（Kubernetes のポリシーエンジン） | 信頼した発行元の署名や証明がないイメージを拒否する | 署名されたイメージに含まれる弱点 | レジストリへの接続、信頼する発行者、ポリシー基盤の運用。[ImageValidatingPolicy](https://kyverno.io/docs/policy-types/image-validating-policy/) |

**最小の設定**

- DHI は Dockerfile の実行段で、例えば `FROM dhi.io/python:3.13` の対応タグを選ぶ。配備用の参照は審査した digest に固定する。
- Distroless は静的バイナリなら `FROM gcr.io/distroless/static-debian13:nonroot` を候補にし、配備用の参照を digest に固定する。
- Pod Security Admission の namespace ラベルと非 root の設定は[強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「実行環境」を使う。
- ValidatingAdmissionPolicy は対象を `matchConstraints` で絞り、Binding の `spec.validationActions: [Deny]` で拒否する。
- Kyverno は `kind: ImageValidatingPolicy`、`spec.validationActions: [Deny]`、`spec.failurePolicy: Fail`。`matchImageReferences` で対象を絞り、`attestors` の `issuer` と `subject` に許可する発行元と署名主体を設定する。`validations` で対象の全イメージに `verifyImageSignatures` の成功を要求する。

**効いていない時**　Pod Security Admission の `warn` や `audit` では拒否しない。免除対象や配備済みの Pod は別途確認する。署名ポリシーの対象外のイメージは検証されない。

**乗り換え**　Kyverno 1.20 では旧 `ClusterPolicy` の `verifyImages` が実行されない。更新前に `ImageValidatingPolicy` に移行する。[Kyverno 1.20 の変更](https://main.kyverno.io/blog/2026/11/12/announcing-kyverno-release-1.20/)

## AI でコードのセキュリティを審査したい

権限やデータフローに関わる見落としを、人が確かめられる指摘として拾う。

**選び方**

- 特定の PR だけなら手元の差分レビュー、PR ごとに指摘が必要なら自動レビュー。人の独立承認が必要なら Copilot の承認を無効にする。
- CodeQL が覆わない対応言語の差分を補うなら AI Scan for PR。差分外の候補を探したいなら repository 全体の審査。
- 対応する警告の修正が滞っているなら Autofix。従来版は public と Code Security のある組織 private/internal が対象で、Agentic には別の有効化・適格条件がある。
- 差分レビューと既定ブランチの審査は対象が異なり補完する。同じ差分に複数のレビューを走らせると観点が重なる。機械で再現できる所見は必須チェックに移行する。[ツール・AI・人の担当](../../assess-security-controls/SKILL.md#ツールai人の担当)

**迷ったら**　重要な差分一つを読み取り専用で審査し、人が根拠と指摘の妥当性を確かめる。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **手元の差分レビュー**（Claude Code `/security-review`、Codex `/review`） | 選んだ差分から認可やデータ開示の懸念を拾う | 差分からたどれない既存の弱点や、伝えていない業務要件 | 読ませる範囲、モデルへのコード送信、人による裏付け。[Claude のコマンド](https://code.claude.com/docs/en/commands)・[Codex のレビュー](https://learn.chatgpt.com/docs/code-review) |
| **PR の自動レビュー**（Copilot code review、Claude Code Review） | PR に所見を残す。Copilot は設定により必須承認に数えられる | 対象外のファイルや実行されなかったレビュー。Claude Code Review 単体の所見ではマージを止めない | GitHub App のアクセス範囲と再レビュー。Claude は Team／Enterprise が対象。[Copilot の設定](https://docs.github.com/en/copilot/how-tos/copilot-on-github/set-up-copilot/configure-code-review)・[Claude Code Review](https://code.claude.com/docs/en/code-review) |
| **GitHub AI Scan for pull requests**（CodeQL が未対応の一部の言語・フレームワークを補う差分検査） | Terraform や Shell など、対応範囲の差分に所見を出す | fork・Dependabot の PR。所見は助言で、ruleset でマージを止められない | public も AI Credits を消費する。組織の private/internal は Code Security または Advanced Security が要り、個人 private は対象外。[一般提供と課金](https://blog.github.com/changelog/2026-10-15-ai-scan-for-pull-requests-generally-available/)・[提供条件と設定](https://docs.github.com/en/enterprise-cloud@latest/code-security/concepts/code-scanning/ai-powered-security-detections) |
| **repository 全体の審査**（GitHub AI Scan for repositories、Claude Security、Codex Security） | 既定ブランチなど、PR の差分外にもある弱点の候補を探す | 解析対象外の経路や、全候補を調べ終えたという保証 | 接続する repository、コードの共有条件、利用量、所見の担当者 |
| **既知の所見の修正支援**（Copilot Autofix、Agentic Autofix） | 対応する警告に修正案を返す。Agentic は関連コードを調べて修正 PR を作る | 既知の警告とは別の新しい弱点。修正後に業務仕様を満たすことも保証しない | 人の審査と回帰テスト。従来版の修正案は AI Credits を消費せず、Agentic は Credits と Actions の計算量を使う。[Autofix の違いと対象](https://docs.github.com/en/code-security/concepts/code-scanning/autofix-for-code-scanning) |

**最小の設定**

- 手元では Claude Code の `/security-review`（`origin` の既定ブランチとの差分）か Codex の `/review` で対象を選ぶ。private のコードをモデルに送れる条件は、手元の checkout から使う場合も確かめる。
- Copilot は ruleset の `Automatically request Copilot code review` を有効にする。人の必須承認を維持するなら `Allow Copilot to approve pull requests` をオフにする。Claude Code Review は GitHub App の対象を選び、手動なら `@claude review` で依頼する。
- AI Scan for PR は code scanning を有効にし、AI Scan の `pr_scan: enabled` を指定する。
- GitHub の全体審査は `repository_scan: enabled` を指定し、既定ブランチの審査を開始する。public preview で、public と対象契約のある組織 private/internal で使える。個人 private は対象外。[GitHub の全体審査](https://docs.github.com/en/code-security/concepts/code-scanning/ai-scan-for-repositories)
- Claude Security は Enterprise の beta。プロジェクトを作り、審査する repository を `Resources` で管理する。Codex Security は Pro／Business／Enterprise／Edu の research preview で、クラウド審査では接続済み GitHub repository の対象を有効にする。[Claude Security](https://support.claude.com/en/articles/14661296-use-claude-security)・[Codex Security](https://help.openai.com/en/articles/20001107-codex-security)
- Copilot Autofix は対象の CodeQL 警告で修正案を開く。Agentic Autofix は適格な repository で有効にし、対象の警告を Copilot に割り当てる。

**効いていない時**　指摘がゼロでも、対象外、予算上限、再実行されていない差分が残る。AI の「問題なし」は合格の証拠に使わない。

**乗り換え**　旧 Claude Security は終了済み。現行の Enterprise 向け beta に移り、プロジェクトの閲覧範囲とスキャンの再開状態を確認する。[終了告知](https://claude.com/changelog/earlier-claude-security-version-retires)

## 製品の AI に承認した操作だけをさせたい

外部文書などの指示にモデルが従っても、他テナントのデータの取得や未承認の変更・送信を防ぐ。

**選び方**

- 情報取得と下書きまでなら読み取り専用。送信や変更まで要るなら、実行部で操作を再認可し、承認した内容を一度だけ受け付ける。
- 外部入力と副作用の両方を扱うなら、実行部の制御と用途別の隔離を組み合わせる。プロンプトを二つ用意して同じ禁止事項を伝えても、実行側の権限は変わらない。

**迷ったら**　最も損失の大きい操作一つについて、モデルが提案できても実行にはどの権限と承認が要るかを決める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **読み取り専用ツール**（取得だけを許す実行権限） | ツール経由の書き込み。主体とテナントの再認可で対象外の取得を拒否する | 取得したデータがモデルへの入力や応答に出る経路 | 取れるデータ・列・件数の管理。[操作ごとの認可](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html) |
| **実行部の再認可と一回限りの承認**（実行時に主体、対象、内容を照合） | 無許可の変更・送信や同じ承認の再利用 | 実行部を経由しない経路や、外部サービス側の重複実行 | 期限、取り消し、再試行の設計と、操作の記録。[取引の承認](https://cheatsheetseries.owasp.org/cheatsheets/Transaction_Authorization_Cheat_Sheet.html) |
| **用途別の隔離と外向き通信制限**（外部文書を読む処理と作用する処理を分ける） | 読み取り処理が送信に使う資格情報を取得したり、許可外の宛先に通信したりするのを防ぐ | 許可済みの宛先での業務認可や、モデルの回答内容 | 処理別の資格情報と許可先の管理。[外向き通信の制限](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html) |

**最小の設定**　[頼む言葉から引く](../../configure-security-controls/SKILL.md#頼む言葉から引く)の「AI に承認した操作だけを実行させたい」で承認と実行を設定する。読み取り専用と隔離は[強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「AI の実行」「実行環境」「通信」を使う。

**効いていない時**　モデルの拒否文だけでは、実行側の拒否を確かめられない。MCP のプロトコル上の認可が通っても、ツールごとのテナントと操作の再認可が必要になる。[MCP の認可](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization)

## CI の AI が読めるものと実行できることを絞りたい

PR のコードやコメントが指示として扱われても、配布用の資格情報、共有領域、書き込みや送信の権限を守る。

**選び方**

- 指摘を返すだけなら読み取り専用。PR のコードを実行するなら使い捨ての隔離環境も使う。
- 結果を GitHub に反映するなら生成と反映の権限を分ける。読み取り専用の差分レビューと反映の承認は補完する。同じシェルの制約を複数箇所で設定しても、内蔵ツールや MCP までは制約できない。
- public でもモデルに渡す資格情報や文脈は保護する。private では外部モデルへコードを渡す条件も確認する。標準 GitHub-hosted runner を使う public の計算料金は US$0。private では GitHub Team に月 US$18 相当の計算枠があり、モデル利用は別に確認する（2026-12-30）。[Actions の課金](https://docs.github.com/en/billing/concepts/product-billing/github-actions)・[プラン別の計算枠](https://docs.github.com/en/billing/reference/product-usage-included)

**迷ったら**　AI がコードの差分だけを読んで指摘を返すジョブから始める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **読み取り専用の差分レビュー**（差分を取り出す処理と AI を分ける） | AI ジョブの GitHub への書き込みや配布資格情報の利用を防ぐ | 提供した差分に含まれる機密や、モデル側の保持 | AI に渡す入力とモデル接続先の管理。[GitHub Actions の安全な利用](https://docs.github.com/en/actions/reference/security/secure-use) |
| **使い捨ての隔離環境**（ジョブごとに作成し廃棄する VM など） | ビルドやテストを伴う作業をホストや他ジョブから隔離する | 許可した送信先への機密混入 | イメージ、外向き通信、マウント、認証ソケットの管理。[サンドボックスの適用範囲](https://code.claude.com/docs/en/sandboxing) |
| **結果の生成と反映の権限分離**（指摘や修正案を出す処理と反映する処理を分ける） | AI の出力からレビューなしでコメント・変更が反映されることを防ぐ | 人が承認した内容そのものの妥当性 | 反映する差分と対象 commit の照合、承認者の運用。[ワークフロー間で渡す入力の扱い](https://docs.github.com/en/actions/reference/security/secure-use) |

**最小の設定**　差分の受け渡しと隔離は[強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「AI の実行」の「外部 PR を見る AI には、差分だけを読み取り専用で渡す」を使う。反映は同じ入口の「ビルドと配布」で生成ジョブと権限を分ける。

**効いていない時**　AI ジョブを読み取り専用にしても、配布ジョブと実行可能な成果物やキャッシュを共有すると権限境界が崩れる。シェル以外に内蔵ツール・MCP・外向き通信も確認する。

## 開発端末と AI から本番へ届く権限を減らしたい

開発端末やそこで動く AI が使える資格情報から、本番の変更を切り離す。

**選び方**　配置は保護されたジョブへ移行し、人の本番操作は運用に必要なものだけを期限付きで許す。端末の AI が人と同じ認証情報を使えるなら、専用の実行環境へ分ける。

**迷ったら**　開発用 CLI と AI のツールが使う ID を一つずつ確かめ、両方から本番の書き込み権限を外す。

| 選択肢 | 許すこと | 限界 | 引き受けるもの |
|---|---|---|---|
| 開発用 ID と保護された配備ジョブ | 端末から開発と PR を行い、本番の配置はジョブで行う | 端末から配備の承認や条件を書き換えられる構成では分離できない | 配備ジョブの権限と承認の保守 |
| 人の短命セッションと期限付き昇格 | 必要な本番の参照や緊急保守を限定して許す | 端末に残るセッションや更新トークンも利用されうる | セッションの保存先と昇格の承認。[AWS IAM Identity Center](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sso.html)・[Google Cloud PAM](https://docs.cloud.google.com/iam/docs/pam-overview) |
| AI 専用の環境と ID | 人の認証キャッシュを引き継がず、提案や開発環境での検査を行う | 本番へ届くツールを接続すれば、そのツールの権限を使える | 開発環境と接続ツールの管理 |

**最小の設定**　[強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ビルドと配布」から「開発端末と AI に、本番を変更できる資格情報を渡さない」を読む。

**効いていない時**　ユーザー名を分けても、共有 SSH agent、CLI の認証キャッシュ、同じ本番用 MCP を使えるなら、その分の実効権限は残る。

## どんな守りや検証が抜けているか知りたい

重要な損失を見落としたまま実装したり、守る条件の証拠がないまま公開したりするのを防ぐ。

**選び方**

- 守る資産や信頼境界が決まっていないなら脅威モデリング。Web の技術要件と証拠をそろえたいなら ASVS。
- 利用者、テナント、対象の状態で結果が変わるなら権限行列と状態遷移テスト。人が期待結果を決め、AI は漏れた条件の候補を出し、テストで判定する。
- 三つは、損失から要件を導き、要件が実装で守られることを確かめる関係にある。同じ許可条件を別々のテスト表で管理すると重なる。public/private のどちらでも自己管理できる。

**迷ったら**　最も重要な操作一つの許せない損失、強制点、期待結果を一行で結ぶ。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **脅威モデリング**（資産、信頼境界、許せない損失から設計を見直す手法） | 守るべき経路や設計条件の抜け | 実装や実環境での強制の成否 | 構成変更に合わせた見直し。[OWASP 脅威モデリング](https://cheatsheetseries.owasp.org/cheatsheets/Threat_Modeling_Cheat_Sheet.html) |
| **OWASP ASVS**（Web アプリケーションの検証要件を定めた規格） | 適用すべき技術要件と証拠の不足 | 製品固有の業務上の正解 | 適用範囲、要件 ID、証拠の維持。[ASVS の要件と版](https://asvs.owasp.org/) |
| **権限行列と状態遷移テスト**（主体・操作・対象・状態ごとの期待結果を実装と照合） | 別テナントからのアクセスや失効後の操作を許すなど、案件固有のルールへの違反 | 行列やテストから漏れた主体、経路、状態 | 期待結果とテストデータの保守。[OWASP の認可回帰テスト](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Regression_Testing_Cheat_Sheet.html) |

**最小の設定**

- 脅威モデルには資産、入口、信頼境界、許せない損失、強制点、証拠の欄を設ける。
- ASVS は公開する Web アプリで Level 2 を起点に、影響が大きい機能は関連する Level 3 の要件も検討する。要件番号は `v5.0.0-1.2.5` の形式で版とともに固定し、適用する要件ごとに証拠を結び付ける。
- 権限行列では例えば同じ「領収書を取得」に「所有テナント＝許可」「別テナント＝拒否」「失効済み＝拒否」を置き、実装とは独立に期待値を定める。[確かめたいことから選ぶ](../../assess-security-controls/SKILL.md#確かめたいことから選ぶ)

**効いていない時**　OWASP Top 10 の項目数や ASVS のチェック数では合否は決まらない。各要件を適用する根拠と、その要件を実装が満たす証拠を対応させる。[OWASP Top 10](https://top10.owasp.org/2025/)

## 侵害や資格情報の悪用に気づき、停止・復旧したい

特権付与や保護データの取得、想定外のプロセス、資格情報の利用を観測し、被害が広がる前に担当者が止められるようにする。

**選び方**

- 業務操作を知りたいならアプリ監査、ノードでの実行を知りたいなら Falco。利用の理由がない場所から早期通知を得たいなら囮を使う。
- 悪用できる時間を縮めたいなら実行 ID の短期資格情報。固定秘密が必要で発行元が回転に対応するならマネージドのローテーション。
- 検知と失効は補完する。同じイベントの通知を複数のツールで出すと対応が重なる。public に置いた囮の通知から、業務環境への侵入までは判断できない。アクセスを限定した保管場所なら、通知から調べる範囲を絞れる。

**迷ったら**　重要な資格情報一つについて、通知を受ける人と旧資格情報を失効できる人を決める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **アプリ監査イベントと通知**（例 Prometheus の通知ルール） | 計測した特権付与や保護データ取得、鍵の発行・失効を通知する | 計測していない経路や通知の不達 | イベントの保持、誤報の調整、当番。[OWASP のログ指針](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html)・[Prometheus の通知ルール](https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/) |
| **Falco**（Linux のカーネルイベントを監視するツール） | 検知ルールに該当する想定外のプロセス起動などを通知する | 未配置ノードや取得漏れのイベント。通知だけでは実行を停止しない | ノード権限、取りこぼしの監視、通知への対応。[イベント欠落](https://falco.org/docs/concepts/event-sources/kernel/dropped-events/)・[Helm の設定](https://raw.githubusercontent.com/falcosecurity/charts/master/charts/falco/values.yaml) |
| **囮の資格情報**（例 Thinkst Canarytokens の AWS Keys） | 本来使われない囮が利用されたことを通知する | 読まれただけの囮や、本物の鍵だけの悪用 | 設置場所と通知先の管理。ホスト型には通知メタデータが渡る。[AWS Keys の設定](https://docs.canarytokens.org/guide/aws-keys-token.html) |
| **実行 ID の短期資格情報・マネージドのローテーション**（期限付きの権限か、提供元が管理する秘密の交換） | 資格情報の利用可能時間を縮め、旧値を失効できる構成を作る | 悪用した主体の特定や、資格情報が有効な間の利用の自動検知 | 新旧の切り替え、クライアントの再読込、既存セッションへの対処。[秘密の失効・回転](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html)・[AWS の回転スケジュール](https://docs.aws.amazon.com/secretsmanager/latest/userguide/rotate-secrets_schedule.html) |

**最小の設定**

- Prometheus は例えば `alert: UnexpectedPrivilegeGrant`、`expr: increase(security_unexpected_privilege_grants_total[5m]) > 0`。アプリで該当イベントを数え、通知を当番へ届ける。ログやメトリクスに資格情報の値を入れない。
- Falco の Helm 設定は対応 Linux ノードで `driver.kind=modern_ebpf`、`falco.json_output=true` とし、JSON の所見を通知先へつなぐ。
- Canarytokens は `AWS Keys` を選び、配置先を示すコメントと担当者の通知先を設定する。業務上の権限がある鍵は囮に使わない。
- 実行 ID の短期資格情報と失効は[強制する場所から構成を選ぶ](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ID と権限の基盤」を使う。固定秘密を AWS Secrets Manager のマネージドのローテーションに任せる場合の設定例は `ScheduleExpression: "rate(7 days)"`。許容できる悪用時間に合わせて間隔を決める。
- AWS Secrets Manager の公示例は秘密一件あたり月 US$0.40、API 呼び出し一万回あたり US$0.05（2026-12-30）。[AWS の料金例](https://aws.amazon.com/secrets-manager/pricing/)

**効いていない時**　通知ゼロでも観測漏れや通知障害があり得る。秘密の新値が発行されても旧値や既存セッションが使える場合がある。停止とバックアップの復元は、各担当者が実行条件を確かめる。

**乗り換え**　Falco 0.44 で legacy eBPF と gRPC 出力が削除された。modern eBPF または対応するカーネルモジュールに移行し、通知の出力先も切り替える。[Falco 0.44 の変更](https://falco.org/blog/falco-0-44-0/)
