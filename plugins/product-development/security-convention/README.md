# security-convention

**止めたい時点と検査できる対象からセキュリティ対策を選び、実際に効くかを証拠で確かめます。** Claude Code と Codex で、repository の公開範囲・予算・実行環境に合う GitHub の設定、ツール、設計手法を比較して組み込めます。 [コンセプト](コンセプト.md)

## 頼めること

| 頼む言葉 | skill | 成果 |
|---|---|---|
| 「非公開（private）の repository でコード解析する選択肢を比べて」 | [select-security-controls](skills/select-security-controls/SKILL.md) | 候補の適用範囲・限界・負担、条件別の推奨、最小設定 |
| 「外部 PR から公開用の資格情報を守る構成にして」 | [configure-security-controls](skills/configure-security-controls/SKILL.md) | 強制する場所と権限境界、設定差分、適用を確認した範囲 |
| 「CI の鍵が漏れた後も配備の守りが効くか確かめて」<br>「今の DB で誰が他社の行を読めるか点検して」 | [assess-security-controls](skills/assess-security-controls/SKILL.md) | 実効権限や失効後の拒否を期待値と照合した差、証拠、未確認の対象 |
| 「秘密の混入を毎回の PR で止めて」 | [automate-security-checks](skills/automate-security-checks/SKILL.md) | 必須チェック、違反と検査不能の判定、停止と通知 |

`select-security-controls` には比較だけでも頼めます。「比べて入れて」なら、利用者が採用案を選んだ後、同じ依頼で設定または検査の自動化まで進みます。利用者が選択を委ねた場合は、条件に合う案と理由を示して進みます。「この repository に足りない守りは？」では、困りごとの表の全項目を既存の対策と照合し、足りない守りと、候補を追加すると覆える範囲を示します。

## 困りごとと選択肢

36 の困りごとについて、選び方、選択肢の比較、最小の設定、効かない場合を持ちます。分類から、[困りごとごとの選択肢の表](skills/select-security-controls/SKILL.md#困りごとから選ぶ)へ進めます。

| 分類 | 困りごと | 選択肢の例 |
|---|---|---|
| [コード・秘密・依存](skills/select-security-controls/SKILL.md#コード秘密依存) | 危険なコードや、自社で禁止した実装を PR で見つけたい<br>秘密を push・履歴・配布物に残したくない<br>脆弱な依存を入れたくない、出荷済みの影響も知りたい<br>依存の更新 PR を回したい<br>依存の取得・実行を制限したい | CodeQL、Semgrep CE／Code、Betterleaks、Dependabot、OSV-Scanner、Renovate |
| [PR と CI](skills/select-security-controls/SKILL.md#pr-と-ci) | 契約によって使える防御が分からない<br>未審査の変更をマージさせたくない<br>外部 PR に書き込み・公開権限を渡したくない<br>審査した Action の版だけを実行したい<br>CI の外向き通信を絞りたい | branch ruleset、CODEOWNERS、zizmor、SHA 固定、Harden-Runner |
| [公開と配備](skills/select-security-controls/SKILL.md#公開と配備) | パッケージや Release の公開に固定鍵を使いたくない<br>クラウドへの配備権限を CI の一部に絞りたい<br>人が承認した成果物だけを配備したい<br>緊急の変更を期限付きで通したい<br>成果物が承認済みのビルドから来たと確かめたい<br>CI・署名・配備の鍵が奪われた後に復旧したい | OIDC／Trusted Publishing、Environment の必須レビュー、artifact attestations、Cosign、鍵の失効と成果物の隔離・再ビルド |
| [GitHub の管理と報告の受付](skills/select-security-controls/SKILL.md#github-の管理と報告の受付) | 複数 repository で防御の設定漏れを見つけたい<br>保護設定や配備権限の変化に気づきたい<br>人の GitHub アカウントを乗っ取りから守りたい<br>脆弱性を非公開で受け付けたい | 組織の ruleset、監査ログ、passkey と組織 2FA、private vulnerability reporting |
| [アプリとデータ](skills/select-security-controls/SKILL.md#アプリとデータ) | ログインとアカウント復旧を守りたい<br>ブラウザや API のトークンを持ち出されても影響を抑えたい<br>別テナントのデータを返したり変更したりしたくない<br>DB の接続・権限・SQL・行を守りたい<br>ブラウザで意図しないコードを実行させたくない<br>Cookie を伴う書き込みを勝手に実行させたくない<br>実際の応答が仕様と守りの設定に合うか知りたい | マネージド IdP、BFF、PostgreSQL RLS、OpenFGA、strict CSP、Playwright |
| [インフラ](skills/select-security-controls/SKILL.md#インフラ) | 危険なインフラ設定を適用・放置したくない<br>IaC の plan・apply・state の権限を分けたい<br>コンテナに不要なものを入れず、危険な Pod を起動させたくない | Checkov、Prowler CLI、plan と apply の ID 分離、Pod Security Admission、Kyverno |
| [AI と開発端末](skills/select-security-controls/SKILL.md#ai-と開発端末) | AI でコードのセキュリティを審査したい<br>製品の AI に承認した操作だけをさせたい<br>CI の AI が読めるものと実行できることを絞りたい<br>開発端末と AI から本番へ届く権限を減らしたい | 差分レビュー、実行時の再認可と一回限りの承認、使い捨ての隔離環境、AI 専用の環境と ID |
| [守りの抜けと侵害への備え](skills/select-security-controls/SKILL.md#守りの抜けと侵害への備え) | どんな守りや検証が抜けているか知りたい<br>侵害や資格情報の悪用に気づき、停止・復旧したい | 脅威モデリング、OWASP ASVS、監査イベントと通知、Falco |

AI と開発端末の対策では、製品の AI、CI で動く AI、開発端末や端末上の AI から本番環境へアクセスできる資格情報と権限を扱います。OS、端末の更新、MDM など端末全体の設定は端末管理者が担当します。

## ほかの plugin と組み合わせる

| 組み合わせる plugin | security-convention が受け取る情報 | security-convention が返す成果 | 相手の plugin がない場合 |
|---|---|---|---|
| [security-design](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/security-design/README.md) | 許さない損失、判断を飛ばしたり守りを書き換えたりできる主体、奪われたときの影響範囲と強制・観測条件 | 候補と適用条件、組み込んだ守り、実効設定と設計の食い違い | 損失と許す操作を依頼と実設定から取る |
| [development-core](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/development-core/README.md) | 変更の正しさを判定する条件、配備を止める段階、日々の検査と結果を受け取る条件 | 守りを強制する設定、検査範囲、違反と検査不能の結果 | 検査の設定担当者が CI 責任者に停止条件を確認する |
| [operations](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/operations/README.md) | 設定と実際の結果が食い違った本番の事例 | 守りを強制する設定と、その実効性を点検する記録 | 点検担当者が本番の担当者に配備後に対策が動いた記録を確認する |
| [go-convention](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/go-convention/README.md)、[react-convention](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/react-convention/README.md) | 言語固有の実装と検査が覆う範囲 | 言語・成果物を横断した候補、既存検査で覆えない対象 | 既存の言語別 CI と成果物を照合する |
| [technical-design](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/technical-design/README.md) | 構成と実効権限、Terraform の適用を止める検査 | plan の検査で覆えない実環境の構成、適用後に必要な証拠 | 実設定を読み、証拠を取得できない構成は未確認にする |

## 導入

plugin 名に `security-convention` を指定すると、四つの公開 skill を使えます。 [導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)
