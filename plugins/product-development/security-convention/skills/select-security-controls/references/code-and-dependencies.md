# コードと依存関係の守り方

**防ぐ場面と、公開範囲・契約から手段を選び、見逃す範囲を別の手段で補う。** 各節では、選び方と選択肢の比較から、最小の設定と見逃す条件までを示す。

確認日 2026-12-30。入れる前に、公式で提供状況・版・料金を確かめる。設定例は実行していない。

## 危険なコードや、自社で禁止した実装を PR で見つけたい

**選び方**

- 対応言語の解析結果を GitHub に集約するなら CodeQL。個人所有の private で組織用の追加契約が使えないなら、自己管理できる解析を選ぶ。 [GitHub の提供条件](https://docs.github.com/en/get-started/learning-about-github/about-github-advanced-security)
- 自社の禁止パターンをローカルルールで止めるなら Semgrep CE。自己管理でファイル間も追うなら、同じルールとコードで Semgrep CE と Opengrep を比べる。
- Semgrep のルールを生かして関数間解析と所見管理を使うなら Semgrep Code。CI 実行で送る所見・メタデータと、ホスト実行で渡すコードの範囲を確かめる。 [Semgrep の送信データ](https://docs.semgrep.dev/metrics)

**組み合わせ**　CodeQL と自社ルールに絞った Semgrep CE は補い合う。同じパターンだけを調べる Semgrep CE と Opengrep は重なる。

**迷ったら**　既存の解析で、直近の PR に適用したい規則を一つ試す。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **CodeQL**（GitHub の静的解析） | 対応言語で、型や関数・ファイルをまたぐデータフローを追う。 | 未対応言語、抽出できないコード、解析モデルにない経路。 | ビルドと抽出の保守。GitHub.com の public は無償で、組織の private は Team／Enterprise Cloud と Code Security（月 US$30／active committer、2026-12-30 確認）が基本。 [セットアップ](https://docs.github.com/en/code-security/concepts/code-scanning/setup-types)・[料金](https://github.com/security/plans) |
| **Semgrep CE**（ローカルで動くルールベースの静的解析） | 禁止 API や引数の形を自作ルールで検出する。外部入力が危険な処理に届くかは関数内で追う。 | 関数をまたぐ経路、ルールで表していない業務上の認可。 | public／private とも自己管理できる。ルールのテストと、エンジン・ルールそれぞれのライセンス確認。 [解析範囲](https://docs.semgrep.dev/semgrep-code/semgrep-pro-engine-intro)・[ライセンス](https://docs.semgrep.dev/licensing) |
| **Opengrep**（関数間・ファイル間も追える OSS の静的解析） | 対応言語で関数・ファイルをまたぐデータフローを追い、既存のパターンルールも使える。 | 言語や構文によって追跡できない経路。 | public／private とも自己管理できる。自社ルールの互換性と追加検出を確かめる。 [機能](https://www.opengrep.dev/)・[CLI](https://www.opengrep.dev/docs/commands/scan.html) |
| **Semgrep Code**（所見管理付きの静的解析） | 既定で関数間を追う。対応言語ではフルスキャンでファイル間も追う。 | PR 差分だけのスキャンではファイル間解析が働かない。 | public／private ともプランと送信条件を確認する。Teams の Code は月 US$30／contributor から（2026-12-30 確認）。 [解析範囲と設定](https://docs.semgrep.dev/semgrep-code/semgrep-pro-engine-intro)・[料金](https://semgrep.dev/pricing/) |

**最小の設定**

- CodeQL は `CodeQL analysis → Default`、`Query suite → Default`。出荷時のビルドや生成コードが既定で抽出できないなら `Advanced` で実際のビルドを使う。マージを止めるなら ruleset の `Require code scanning results` で `CodeQL` を指定する。 [マージ保護](https://docs.github.com/en/code-security/concepts/code-scanning/merge-protection)
- Semgrep CE のローカルルールと CI の判定は [検査の自動化の「対象から検査を選ぶ」](../../automate-security-checks/SKILL.md#対象から検査を選ぶ) の「同種の弱点」を使う。
- Opengrep は `opengrep scan --config "$rules" --error "$source"`。ファイル間を追うなら `--enable-interfile` を加え、対象ルールで `options: {taint_interfile: true}` にする。 [ファイル間解析の設定](https://github.com/opengrep/opengrep/blob/main/docs/interfile/05-cli-and-tools.md)
- Semgrep Code は `Settings → General → Code → Cross-file analysis` をオンにし、フルスキャンを回す。

**効いていない時**　解析が有効でも、抽出されない言語・ファイルは対象外。CodeQL のマージ保護は merge queue のグループと Default setup が解析する Dependabot PR に適用されない。 [マージ保護の適用範囲](https://docs.github.com/en/code-security/concepts/code-scanning/merge-protection)

**乗り換え**　更新が終了した CodeQL Action v3 を使う workflow は v4 へ移行する。 [終了告知](https://blog.github.com/changelog/2025-10-28-upcoming-deprecation-of-codeql-action-v3/)

## 秘密を push・履歴・配布物に残したくない

コミットや生成物に混入した API キーなどが、他者に取得されて使われるのを防ぐ。

**選び方**

- 開発者の端末設定に依存せず受理前に拒否するなら、repository の Push protection。個人向けの設定は適用範囲が異なる。 [Push protection](https://docs.github.com/en/code-security/concepts/secret-security/push-protection)
- 配布物や独自形式まで見るなら Betterleaks。個人所有の private や Secret Protection の契約がない private でも使える。
- 既存 Gitleaks で必要な履歴・配布形式を検査でき、検査対象の収集エラーを区別できるなら維持する。同じ対象で Betterleaks が同等以上なら移行候補にする。

**組み合わせ**　Push protection と配布物を調べる Betterleaks は補い合う。同じ対象とルールで Betterleaks と Gitleaks を常時回すと重なる。

**迷ったら**　push の受理前に止めるか、履歴・配布物を調べるかを先に決める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **GitHub Secret scanning／Push protection**（履歴の検知と push 受理前の拒否） | 対応形式の秘密を検知し、push protection の対応形式は GitHub が受理前に拒否する。 | 未追跡の生成物、対象外の形式・経路。許可された bypass は通る。 | GitHub.com の public は標準の保護が無償。組織の private は Team／Enterprise Cloud と Secret Protection（月 US$19／active committer、2026-12-30 確認）が基本。 [対応形式](https://docs.github.com/en/code-security/reference/secret-security/supported-secret-scanning-patterns)・[料金](https://github.com/security/plans) |
| **Betterleaks**（Git 履歴やファイルを調べるローカルスキャナー） | 渡した履歴、作業ツリー、配布物から既定・自社ルールに合う候補を検知する。 | 取得していない ref、未対応のアーカイブ形式。PR の必須チェックではマージを止められるが、push は止められない。 | public／private とも自己管理できる。対象と検出除外を管理し、ログで値を伏せる。 [使い方](https://github.com/betterleaks/betterleaks)・[v2 の変更](https://github.com/betterleaks/betterleaks/releases/tag/v2.0.3) |
| **Gitleaks**（既存ルールを維持できるローカルスキャナー） | 既存の自社ルールで Git 履歴やファイルを調べる。 | Gitleaks に入力していない履歴・ファイルや、ルールが対象にしない形式の秘密は検出できない。 | public／private とも CLI を使える。既存ルールと対象を保守し、組織が公式 Action を使う場合は CLI と異なる利用条件を確認する。 [CLI](https://github.com/gitleaks/gitleaks)・[公式 Action](https://github.com/gitleaks/gitleaks-action) |

**最小の設定**

- GitHub は repository の `Secret scanning` と `Push protection` を有効にする。有効性確認を使う場合は発行元への候補送信を許せるか確かめる。 [Push protection の設定](https://docs.github.com/en/code-security/how-tos/secure-your-secrets/prevent-future-leaks/enable-push-protection)・[有効性確認](https://docs.github.com/en/code-security/concepts/secret-security/validity-checks)
- Betterleaks の履歴・ファイル指定、伏字、検出と異常の終了値の区別は [検査の自動化の「対象から検査を選ぶ」](../../automate-security-checks/SKILL.md#対象から検査を選ぶ) の「秘密の混入」を使う。候補の外部送信を避ける構成では、発行元での検証を有効にする Betterleaks v2 の `-v` を使わない。
- Gitleaks CLI を維持するなら、履歴に `gitleaks git --redact --exit-code=10 "$repository"`、ファイルに `gitleaks dir --redact --exit-code=10 "$files"`。

**効いていない時**　浅い clone で必要な ref が欠けていると、検出結果が空でも履歴を調べ切れていない。履歴から候補を消した後も、漏れた資格情報は発行元で失効・交換する。 [漏えい時の対応](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html)

**乗り換え**　Gitleaks は新機能の受け入れを終了し、セキュリティ修正は継続する。新たに必要な機能があるなら Betterleaks を比較する。 [保守方針](https://github.com/gitleaks/gitleaks)

## 脆弱な依存を入れたくない、出荷済みの影響も知りたい

既知の脆弱性がある依存の追加を止め、後から勧告が出たときに影響を受ける配布版を特定する。

**選び方**

- 既存依存の勧告通知なら Dependabot alerts。GitHub 上で依存差分も止めたいなら Dependency Review を足す。
- Code Security のない private で PR の依存差分を止めるなら OSV-Scanner。依存名の送信を避けるなら、承認済みのローカル DB を使う。
- Go で修正順を決めるために脆弱な関数への経路を知りたいなら govulncheck。出荷後のコンテナへの影響を知りたいなら、出荷 digest を Trivy で調べるか、Syft の SBOM を保存して Grype で繰り返し調べる。

**組み合わせ**　PR 差分審査と出荷 digest の再検査は補い合う。追加の部品や勧告が得られないなら、同じイメージへの Trivy と Grype は重なる。

**迷ったら**　GitHub を使っているなら、まず Dependabot alerts の対象に実際の lockfile が含まれるか確かめる。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **Dependabot alerts／security updates**（GitHub の勧告通知と修正 PR） | dependency graph に載った既存依存の勧告を通知し、対応する場合は修正 PR を作る。 | graph にない部品、実際の出荷物に収録された版。 | public／private とも基本機能を使える。通知の担当と修正 PR のレビューを持つ。 [アラート](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependabot-alerts)・[修正 PR](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependabot-security-updates) |
| **Dependency Review**（GitHub の依存差分審査） | PR が加える既知の脆弱な依存や、許可条件を外れたライセンスでマージを止める。 | graph にない間接依存、マージ後に出た勧告。 | 閾値とライセンス方針を決める。GitHub.com の public は無償で、組織の private は CodeQL と同じ Code Security の契約条件が適用される。 [提供条件と対象](https://docs.github.com/en/code-security/concepts/supply-chain-security/dependency-review)・[Action の設定](https://github.com/actions/dependency-review-action) |
| **OSV-Scanner**（多言語の依存を勧告 DB と突き合わせるスキャナー） | 対応 lockfile・SBOM（ソフトウェア部品表）などから、既知の脆弱版や登録済みの悪性版を検出する。 | 抽出できない部品や DB にない勧告。完全オフラインでは脆弱な関数への呼び出し解析も無効になる。 | public／private とも使える。依存情報を外部に出せないときはローカル DB とその鮮度を管理する。 [PR 差分と定期検査](https://google.github.io/osv-scanner/github-action/)・[オフライン](https://google.github.io/osv-scanner/usage/offline-mode/) |
| **govulncheck**（Go の脆弱な関数を調べるスキャナー） | ソースでは呼び出し経路を追い、出荷バイナリではシンボルを調べる。 | 反射を介する一部の経路、Go 以外の OS パッケージ。 | public／private とも使える。出荷時のビルド条件をそろえ、外部接続を制限する場合は自前の DB と依存を用意する。 [Go の仕様](https://pkg.go.dev/golang.org/x/vuln/cmd/govulncheck) |
| **Trivy または Syft＋Grype**（最終イメージのスキャナー、または部品表の生成と再検査） | 出荷したイメージの digest とプラットフォームごとに OS・言語パッケージを調べる。 | 部品表にない部品やアプリからの到達性。 | public／private とも使える。最終イメージへのアクセス、脆弱性 DB の更新、SBOM の保管と公開範囲を管理する。 [Trivy](https://trivy.dev/docs/latest/target/container_image/)・[Syft と Grype](https://oss.anchore.com/docs/guides/vulnerability/getting-started/) |

**最小の設定**

- Dependabot は `Dependency graph`、`Dependabot alerts`、修正 PR も必要なら `Dependabot security updates` を有効にする。
- Dependency Review Action を必須チェックにする。マージを止める条件に応じて設定する。たとえば high 以上の新規脆弱性でマージを止めるなら、`fail-on-severity: high` を指定する。[Dependency Review Action の設定](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/manage-your-dependency-security/configure-dependency-review-action)
- OSV-Scanner の lockfile・SBOM とローカル DB の設定は [検査の自動化の「対象から検査を選ぶ」](../../automate-security-checks/SKILL.md#対象から検査を選ぶ) の「配布済みの依存」を使う。OSV-Scanner の PR 用再利用 workflow で GitHub の code scanning が使えないなら `upload-sarif: false` にし、CI の結果を使う。
- govulncheck は Go モジュールで `govulncheck ./...`、出荷バイナリなら `govulncheck -mode binary "$binary"`。
- 出荷 digest を指定した `"$image"` に `trivy image "$image"`、または `syft "$image" -o cyclonedx-json > "$sbom"` と `grype "sbom:$sbom"` を使う。

**効いていない時**　graph に間接依存がない、DB が古い、現在のソースだけを調べて配布中の旧版を調べていない場合は見逃す。アラートは長期間活動のない repository で停止する場合もある。 [Dependabot の停止条件](https://blog.github.com/changelog/2026-11-10-dependabot-alerts-will-pause-on-inactive-repositories/)

**乗り換え**　Grype の旧 DB スキーマ v5 は 2026-03-06 に更新終了。v0.88.0 未満なら現行 DB を読める版に移行する。 [終了告知](https://oss.anchore.com/docs/announcements/grype-db-v5-eol/)

## 依存の更新 PR を回したい

**選び方**

- GitHub 上で対応エコシステムを定期更新するなら Dependabot version updates。
- 複数ホストで同じ規則を使う、依存ごとの細かな条件を扱う、コンテナ digest も更新するなら Renovate。

**組み合わせ**　Renovate の通常更新と Dependabot alerts は補い合う。同じ依存の通常更新を両ボットで回すと重なる。

**迷ったら**　今のボットで、次に予定している更新を一件表現できるか確かめる。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **Dependabot version updates**（GitHub の定期更新 PR） | 対応エコシステムの通常更新を提案し、既定では新しい版の公開から 3 日待つ。セキュリティ更新は待機の対象外。 | 非対応の依存や、開発者が手動で取得する版。 | GitHub.com の public／private とも使える。更新の対象と頻度を管理する。 [設定](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference)・[待機の既定値](https://blog.github.com/changelog/2026-07-14-dependabot-version-updates-introduce-default-package-cooldown/) |
| **Renovate**（複数ホスト・エコシステムを扱う更新ボット） | `packageRules` で依存ごとにまとめ方や待機を変え、設定次第でコンテナの digest や独自形式の依存も更新する。 | 対応マネージャーや自作の抽出ルールで拾えない依存。 | public／private とも自己管理かホスト版を選べる。ホスト版なら App へ渡す権限、自己管理なら runner と設定を保守する。 [設定](https://docs.renovatebot.com/configuration-options/)・[提供形態](https://docs.renovatebot.com/mend-hosted/overview/) |

**最小の設定**

- Dependabot は `.github/dependabot.yml` で `version: 2`。各 `updates` に例えば `package-ecosystem: npm`、`directory: "/"`、`schedule: {interval: weekly}`、`cooldown: {default-days: 3}`。
- Renovate は `renovate.json` に例えば `{"extends":["config:recommended"],"minimumReleaseAge":"3 days","internalChecksFilter":"strict"}`。対象レジストリが公開時刻を返すか確かめる。

**効いていない時**　マニフェストの場所や private registry のアクセス設定が違うと更新候補が欠ける。更新ボットがパッケージの公開から更新 PR を出すまでの待機時間は、開発者が手動で依存を取得するときには適用されない。 [Dependabot の設定](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference)・[Renovate の設定](https://docs.renovatebot.com/configuration-options/#minimumreleaseage)

## 依存の取得・実行を制限したい

審査していない版を取得し、未承認のインストールスクリプトが開発端末や CI で動くのを防ぐ。

**選び方**

- 既存 npm で lockfile 固定とスクリプト制限を始めるなら npm。固定済み依存にも待機基準を再適用したいなら pnpm。
- Python で解決する版やソースビルドを制限するなら uv。
- 開発端末と CI の両方で、既知の悪性版を取得前に拒否するなら、取得経路に Socket Firewall を置く。

**組み合わせ**　取得時の firewall とインストールスクリプトの許可制は補い合う。同じ Node.js の依存ツリーに npm と pnpm の lockfile を持つと、固定と審査が重なる。

**迷ったら**　今のパッケージマネージャーで、レビュー済み lockfile によるインストールから始める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **npm**（Node.js のパッケージマネージャー） | 固定 lockfile から導入し、依存スクリプトを抑止または許可制にする。新規解決には公開からの待機を設定できる。 | 既に固定した悪性版、許可済みスクリプトの悪意。 | public／private とも使える。lockfile と実行許可のレビューが要る。 [固定インストール](https://docs.npmjs.com/cli/v12/commands/npm-ci/)・[スクリプトの承認](https://docs.npmjs.com/cli/v12/commands/npm-approve-scripts/) |
| **pnpm**（固定済み依存も再検査できる Node.js のパッケージマネージャー） | 公開後の待機時間を設定し、lockfile の版にも適用できる。未承認の依存ビルドを拒否する。 | 公開後の最低待機時間を過ぎた版が悪性かどうかや、承認済みコードの挙動は判定しない。 | public／private とも使える。公開時刻を返すレジストリと版ごとのビルド承認を管理する。 [依存解決](https://pnpm.io/settings/dependency-resolution)・[ビルド設定](https://pnpm.io/settings/build) |
| **uv**（Python のパッケージマネージャー） | 解決時に新着版を除外し、固定 lockfile から同期する。依存の配布用ソースからの新規ビルドも制限できる。 | 固定済みの悪性版や wheel に含まれるコードの悪意。 | public／private とも使える。公開時刻と対象環境向け wheel の有無を確認する。 [公開時刻の設定](https://docs.astral.sh/uv/reference/settings/#exclude-newer)・[同期の設定](https://docs.astral.sh/uv/reference/cli/#uv-sync) |
| **Socket Firewall**（パッケージマネージャーの取得を検査するプロキシ） | 対応クライアントの取得時に、既知の悪性版などを拒否する。 | Socket Firewall を経由しない取得や、ローカルキャッシュにあるパッケージは検査しない。未判明の悪性版は検出できない。 | public／private とも外部 API に出す情報を確認する。private registry や組織ポリシーは Enterprise の提供範囲。 [Free の対応範囲](https://docs.socket.dev/docs/socket-firewall-free)・[提供形態](https://docs.socket.dev/docs/socket-firewall-overview) |

**最小の設定**

- npm と uv の新規解決時に適用する公開後の待機時間と、npm のスクリプト制限の設定は、[設定手順の一覧](../../configure-security-controls/SKILL.md#頼む言葉から引く) の「npm の未承認スクリプトを止めて」の行からたどる。固定は npm なら `npm ci`、uv なら `uv sync --locked`。uv でソースビルドも禁止するなら `--no-build` を加える。
- pnpm は `pnpm-workspace.yaml` に `minimumReleaseAge: 4320`（分）、`minimumReleaseAgeStrict: true`、`minimumReleaseAgeIgnoreMissingTime: false`、`trustLockfile: false`、`strictDepBuilds: true`。CI は `pnpm install --frozen-lockfile` を使う。11 以降は `allowBuilds: {"example-native@1.2.3": true}` で必要な版のビルドだけを許可する。12.11.0 以降は `permissions: {"example-native@1.2.3": {build: true}}` でも指定でき、同じ依存では `permissions` が優先する。
- Socket Firewall Free は、対応する取得コマンドを `sfw` 経由で実行する。npm の通常取得なら `sfw npm install`。

**効いていない時**　公開時刻を返さない private registry では、時刻を必須にした pnpm は依存を解決できない。uv の `--no-build` でも、キャッシュ済み wheel の利用や editable 依存のビルドは起こり得る。 [pnpm の公開時刻](https://pnpm.io/settings/dependency-resolution#minimumreleaseageignoremissingtime)・[uv のビルド制限](https://docs.astral.sh/uv/reference/cli/#uv-sync--no-build)

**乗り換え**　pnpm 10 の `onlyBuiltDependencies` など旧ビルド許可設定は 11 で廃止された。`allowBuilds` へ移行する。 [移行方法と `permissions` の優先順位](https://pnpm.io/settings/build)
