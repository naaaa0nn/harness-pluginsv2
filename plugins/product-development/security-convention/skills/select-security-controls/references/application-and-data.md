# アプリケーションとデータを守る選択肢

**守る境界ごとに対策を選び、届かない範囲を別の境界の対策で補う。** 各節は、選び方、選択肢の比較、最小の設定、効いていない時の順に並ぶ。

確認日 2026-12-30。入れる前に、公式で提供状況・版・料金を確かめる。設定例は実行していない。

以下の対策は public・private どちらのリポジトリでも使える。利用者情報や認可の関係データを外部に預けられるか、検査ログを誰が読めるかは個別に確認する。

## ログインとアカウント復旧を守りたい

ログイン、認証器の追加、アカウント復旧のどこからも第三者に本人として入らせない。

**選び方**

- 顧客の登録と復旧の運用を委託できるなら、マネージド IdP。Auth0 Free は月 US$0、月間アクティブユーザー25,000人まで（2026-12-30 確認）。[料金表](https://auth0.com/pricing)
- 社員や管理者に耐フィッシング認証を必須にし、退職時のアクセス停止を一か所で扱うなら、既存の組織 IdP。
- 利用者データの保管場所を自組織で管理し、認証基盤の復旧も運用できるなら、自己管理 IdP。
- 顧客と管理者で求められる認証の保証が違えば、用途の異なる IdP は補い合う。同じ利用者・同じ認証条件で入口を二つ持つと運用が重なる。

**迷ったら**　管理者を一人想定し、認証器を紛失したときに何を本人確認に使うかを決める。[NIST のアカウント復旧要件](https://pages.nist.gov/800-63-4/sp800-63b.html#account-recovery)

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **マネージド IdP**。登録と認証を運用するサービス。例は Auth0 Universal Login。[設定](https://auth0.com/docs/authenticate/database-connections/passkeys/configure-passkey-policy) | パスキーを選んだ利用者が、偽サイトでその認証器を使うこと | 標準 DB 接続に残るパスワード経由のログイン | 個人データの委託、契約、復旧方針 |
| **組織の IdP**。社員の認証を一元管理するサービス。例は Microsoft Entra ID。[設定](https://learn.microsoft.com/en-us/entra/identity/conditional-access/policy-admin-phish-resistant-mfa)・[適用条件](https://learn.microsoft.com/en-us/entra/identity/authentication/concept-authentication-strengths) | 適用対象で、耐フィッシング要件を満たさない認証 | 適用外のアプリやアカウントを使ったログイン | 退職時のアクセス停止、認証器の配備、非常用アカウント |
| **自己管理 IdP**。認証基盤を自組織で運用する方式。例は Keycloak。[設定](https://www.keycloak.org/docs/latest/server_admin/) | パスキー必須のフローで、条件を満たさない認証 | 復旧や別の認証フローに残った弱い本人確認 | 更新、冗長化、復旧、監査 |

**最小の設定**

- Auth0 は認証用のドメインを先に決め、`Universal Login` と `Identifier First` を有効にする。対象の DB 接続で `Passkey for login` と `Passkey on signup` を `Allow` にする。
- Entra ID は対象のユーザーとアプリに `Grant > Require authentication strength = Phishing-resistant MFA` を設定し、適用を確認して `Enable policy = On` にする。
- Keycloak は `WebAuthn Passwordless Policy > User Verification Requirement = Required` とし、対象の認証フローで `WebAuthn Passwordless` の実行を `Required` にする。登録には `WebAuthn Register Passwordless` を使う。
- 管理者の復旧には例として、登録済みの予備認証器か、運用者による本人確認を要求する。復旧時は本人に通知し、紛失した認証器を失効させる。

**効いていない時**　パスキーを追加しても、本人確認の保証が弱い復旧・認証器追加・代替ログインが残ると、そこから同じアカウントに入れる。

## ブラウザや API のトークンを持ち出されても影響を抑えたい

ブラウザから OAuth トークンを取り出せる経路を減らし、持ち出されたトークンだけでの API 利用を防ぐ。

**選び方**

- 自社ブラウザアプリでトークンをサーバー側だけで保持できるなら、BFF＋サーバー側セッション。
- トークンをクライアントに渡す API で、認可サーバーと API の両方が対応するなら、DPoP。
- 管理下のサービス間で証明書の発行・更新を既に運用しているなら、OAuth mTLS の証明書束縛。
- ブラウザから BFF、BFF から API のように守る区間が違えば、BFF と鍵束縛は補い合う。同じクライアントと API の間で DPoP と証明書束縛の両方を求めると目的が重なる。

**迷ったら**　トークンを持つプロセスと、どの操作でそのセッションを失効できるかを一つずつ書き出す。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **BFF＋サーバー側セッション**。画面専用のバックエンドが OAuth トークンを保持する。[ブラウザ向け OAuth](https://www.rfc-editor.org/rfc/rfc10017.html#section-6.1) | ブラウザの JavaScript へのトークン受け渡しと、失効済みセッションの利用 | ログイン中のブラウザからの不正操作 | サーバーのセッション保管、失効、CSRF 対策 |
| **DPoP**。OAuth トークンをクライアントの鍵に結び付ける規格。[RFC 9449](https://www.rfc-editor.org/rfc/rfc9449.html) | 対応する鍵で署名した証明のないトークン利用 | 同じクライアント上で鍵まで使われる場合 | 発行側と API の対応、証明の再利用対策 |
| **OAuth mTLS の証明書束縛**。トークンを相互 TLS で提示するクライアント証明書に結び付ける規格。[RFC 8705](https://www.rfc-editor.org/rfc/rfc8705.html#section-3) | トークンに対応する証明書の秘密鍵を持たないクライアントからの利用 | 証明書の秘密鍵も使われる場合 | 証明書の発行・更新・失効、TLS 終端の構成 |

**最小の設定**

- BFF とサーバー側セッションは [構成の選択](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ブラウザ」の「OAuth のトークンはサーバーに置く」と「セッションはサーバーで失効させる」を使う。
- DPoP は対応する認可サーバーのクライアント登録で `dpop_bound_access_tokens: true`。API は `Authorization: DPoP` を要求し、トークンに結び付けた鍵との一致、HTTP 要求に対応する DPoP の所持証明、その有効期間を検証する。
- OAuth mTLS は対応する認可サーバーでクライアント登録の `tls_client_certificate_bound_access_tokens: true`。API は相互 TLS で得た証明書の指紋とトークンの `cnf.x5t#S256` を照合する。

**効いていない時**　別の API 経路で Bearer トークンがそのまま通ると鍵束縛が効かない。DPoP は短い証明の有効期間を設け、同じ証明の再利用まで拒否する場合は、受付期間中に `jti` を共有ストアで一度だけ受理する。

## 別テナントのデータを返したり変更したりしたくない

データを返す処理と変更を確定する処理で、主体・操作・対象・対象の現在の状態をもとに認可する。

**選び方**

- API が対象と業務上の状態を知っているなら、アプリの認可＋権限行列。
- 一覧やバッチが同じ PostgreSQL の表を読むなら、RLS も使う。
- 複数サービスが同じ共有・委任関係で判定するなら、共通認可サービス。外部に置く場合は関係データを預けられることが条件。
- アプリの操作認可と RLS の行制限は補い合う。アプリと認可サービスで同じ共有ルールを独立に判定すると重なる。

**迷ったら**　一つの重要な読み取りについて、主体・操作・対象・対象の状態の組ごとに、誰がどのテナントの何を読めるかを権限行列に書く。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **アプリの認可＋権限行列**。操作ごとの許可条件をアプリで強制し、主体と対象の組ごとに結果を確かめる。[認可](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html)・[回帰テスト](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Regression_Testing_Cheat_Sheet.html) | 一覧・更新・送信などの越権と、行列に載せた条件の回帰 | アプリを通らない DB アクセス | 許可条件と入口の一覧の保守 |
| **PostgreSQL RLS**。DB がロールと条件を照合し、操作できる行を絞る。[行セキュリティ](https://www.postgresql.org/docs/current/ddl-rowsecurity.html) | 共有表でアプリ側のテナント条件が抜けたときの越権 | メール送信などの副作用や、RLS を適用しない権限からの操作 | 行ポリシーと実行ロール、接続プール内の主体の管理 |
| **共通認可サービス**。例は主体と対象の関係から許可を判定する OpenFGA。[モデルのテスト](https://openfga.dev/docs/modeling/testing)・[判定結果の鮮度](https://openfga.dev/docs/interacting/consistency) | 複数サービスにまたがる共有・委任の判定の食い違い | 判定を呼ばない処理や、未反映の関係変更 | 関係データの同期、判定の遅延、障害時の拒否 |

**最小の設定**

- アプリの認可は [構成の選択](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「アプリケーション」の「認可は、返却と変更の処理で決める」を使う。行列は [点検の選択](../../assess-security-controls/SKILL.md#確かめたいことから選ぶ)の「誰に何が見えるか抜けなく確かめて」へ。
- RLS は [DB の選択肢](#db-の接続権限sql行を守りたい)の設定を使う。
- OpenFGA の API で、失効直後の状態に基づく必要がある認可判定には `consistency: HIGHER_CONSISTENCY` を指定する。モデルと合成の関係データは `fga model test --tests /fixture/authorization.fga.yaml` で照合する。

**効いていない時**　一覧・件数・添付・バッチの一部で判定が抜ける。認可サービスに関係変更が未反映なら、キャッシュを経由しない指定でも失効は効かない。

## DB の接続・権限・SQL・行を守りたい

**選び方**

- 接続できるネットワークや主体を絞りたいなら、自己管理 DB は接続規則、マネージド DB は提供者のネットワーク制御と接続認証を使う。どちらも TLS を組み合わせる。
- 実行ロールから DDL や権限変更を外すなら、所有・移行・実行ロールの分離とスキーマ権限。
- アプリや DB 内で外部入力を SQL に使うなら、値のパラメーター化。列名や並び順の指定が要るなら、許可リストから固定クエリまたは固定の断片を選ぶ。
- 共有表で行の境界を強制するなら、非所有・`NOBYPASSRLS` の実行ロールと RLS。業務上の操作の可否はアプリでも判定する。
- 四つは異なる境界を守る。同じ区間の接続元を同じ条件でネットワークと HBA の両方に設定すると、送信元の制限が重なる。HBA が担う DB・ロール単位の認証は別に必要。

**迷ったら**　最初に本番アプリが実際に使う DB ロールを特定し、所有権、`CREATE`、`search_path` を確かめる。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **接続元の制限＋TLS と接続認証**。[PostgreSQL の接続規則](https://www.postgresql.org/docs/current/auth-pg-hba-conf.html)・[Amazon RDS の IAM 認証](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.IAMDBAuth.html) | 許可外の送信元、認証に失敗した接続、平文接続 | 正規の接続を使った越権 | 接続経路、証明書、資格情報の更新 |
| **所有・移行・実行ロールの分離＋スキーマ権限**。[ロール](https://www.postgresql.org/docs/current/sql-createrole.html)・[スキーマ](https://www.postgresql.org/docs/current/ddl-schemas.html) | 実行ロールによる許可外の表操作、定義や権限の変更、名前解決への介入 | 許可された操作の範囲内での越権 | ロールの所属、所有者、移行と権限付与の管理 |
| **SQL のパラメーター化＋識別子の許可リスト**。[OWASP の SQL 対策](https://cheatsheetseries.owasp.org/cheatsheets/SQL_Injection_Prevention_Cheat_Sheet.html) | 値や並び順などの外部入力による SQL 構造の変更 | 正しく組み立てたクエリが本来許されない行を返すこと | 固定クエリ、許す識別子と並び順の保守 |
| **PostgreSQL RLS**。行の条件を DB で強制する。[行セキュリティ](https://www.postgresql.org/docs/current/ddl-rowsecurity.html) | 許可条件に合わない行の読み取りと書き込み | `BYPASSRLS` やスーパーユーザーによるアクセス、表全体への `TRUNCATE` | 対象表ごとのポリシーとトランザクションごとの主体 |

**最小の設定**

- 接続は [構成の選択](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「通信」の「DB は非公開にし、送信元を絞って TLS でつなぐ」と「データストア」の「接続を主体や用途ごとに認証する」「接続枠と時間に上限を置く」を使う。自己管理の HBA とマネージドの短命認証を選び分ける。
- ロールとスキーマは [DB のロールの構成](../../configure-security-controls/SKILL.md#頼む言葉から引く)の「所有者と実行ロールを分け、必要な操作だけを付与する」を使う。`public` スキーマは名前で判断せず、実際の作成権限と検索順を見る。PostgreSQL 15 以降の新規 DB と異なり、14 以前から更新した DB では `public` の `CREATE` が `PUBLIC` に残り得る。
- SQL は「構成の選択」の「アプリケーション」の「SQL は値をバインドし、構造は原則固定クエリから選ぶ」を使う。文字列連結を継続検査するなら [検査の自動化](../../automate-security-checks/SKILL.md#対象から検査を選ぶ)の「SQL 本文の組み立て」から規則と検出範囲を開く。
- RLS は「構成の選択」の「データストア」の「RLS で行を絞る表では、主体をトランザクションごとに渡す」を使う。既存構成の点検は [点検の選択](../../assess-security-controls/SKILL.md#確かめたいことから選ぶ)の「この DB の接続と権限を点検して」へ。

**効いていない時**　自己管理 DB の HBA で広い規則が先に合致する、またはクライアントがサーバー名を検証しないと接続の保護が弱まる。[TLS の検証モード](https://www.postgresql.org/docs/current/libpq-ssl.html)
アプリが所有者ロールに切り替えられる、動的 SQL に未検証の識別子を渡す、といった場合にも各境界が効かない。DB がテナントをアプリの申告だけで決める構成では、共有ロールの資格情報まで奪われると RLS の行境界を越えられる。

**乗り換え**　PostgreSQL の MD5 パスワード認証は非推奨。クライアントの対応を確認し、パスワードを再設定して SCRAM に移行する。[パスワード認証の移行手順](https://www.postgresql.org/docs/current/auth-password.html)

## ブラウザで意図しないコードを実行させたくない

画面に届いたデータや第三者の配信内容から、審査していない JavaScript が実行されるのを防ぐ。

**選び方**

- 動的 HTML なら応答ごとの nonce を使う strict CSP。静的 HTML を固定して配るならハッシュ方式。
- 対応するブラウザで DOM の HTML 挿入を制限したいなら、Trusted Types。HTML が業務上必要なら、HTML をサニタイズする Trusted Types ポリシーだけを許可する。
- 固定された外部資産を読み込むなら、SRI。内容が随時変わる資産は固定版か自サイト配信を選べる場合に切り替える。
- strict CSP と Trusted Types は、スクリプトの許可と DOM 操作を別々に守る。同じ外部スクリプトの同じハッシュを CSP と SRI で照合する範囲は重なる。

**迷ったら**　認証後の画面を一つ選び、そこで動くスクリプトを列挙して strict CSP で許可するものを決める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **strict CSP**。応答ヘッダーで、許可したスクリプトの実行に絞る。[CSP](https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/CSP#strict_csp) | 応答の nonce や許可したハッシュに合わないスクリプトの実行 | 許可済みスクリプト自身が行う危険な処理 | テンプレート、キャッシュ、スクリプトの読み込み順の調整 |
| **Trusted Types**。対応ブラウザで、危険な DOM 操作に渡せる値を制限する。[強制](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/require-trusted-types-for)・[許可するポリシー](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/trusted-types) | 未処理の文字列が `innerHTML` などに渡ること | 誤ったサニタイズや、未対応ブラウザの操作 | 動作対象のブラウザ、DOM 操作とポリシーの保守 |
| **SRI**。外部の固定資産を、ブラウザがハッシュで照合する。[Subresource Integrity](https://developer.mozilla.org/en-US/docs/Web/Security/Defenses/Subresource_Integrity) | CDN が返すスクリプトや CSS の差し替え | 最初に固定した内容の問題や、照合対象に含めない資産の変更 | 更新ごとのハッシュ再計算、CDN の CORS 設定 |

**最小の設定**

- strict CSP と Trusted Types は [構成の選択](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ブラウザ」の「表示データをコードとして実行させない」を使う。
- SRI は審査した固定版の資産に `integrity="sha384-〈資産のハッシュを Base64 化した値〉"` と `crossorigin="anonymous"` を指定する。CDN 側はサイトを許可する CORS 応答を返す。

**効いていない時**　`Content-Security-Policy-Report-Only` は観測用で、実行を止めない。未対応ブラウザには Trusted Types が効かず、SRI は指定した資産だけを照合する。

## Cookie を伴う書き込みを勝手に実行させたくない

ブラウザがセッション Cookie を自動送信しても、許可した画面からの要求だけで状態を変更する。

**選び方**

- 同一オリジンの UI からの書き込みに限定できるなら、Origin・Fetch Metadata で照合する。
- ヘッダーを送れないクライアントや許可した別オリジンの連携も必要なら、CSRF トークンを使う。
- Cookie の送信を狭められるなら SameSite を併用する。外部 IdP からの復帰には、ログイン処理に使う短命の Cookie をセッション Cookie とは別に設けることを検討する。
- SameSite の送信制限とサーバーでの要求検証は補い合う。書き込みを同一オリジンの UI からの要求に限定できる構成では、Origin・Fetch Metadata の検証と CSRF トークンは、クロスサイト要求による書き込みを防ぐ目的で重なる。

**迷ったら**　一つの書き込み入口で、許可するオリジンと送信元を確認できない場合の扱いを決める。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **Origin・Fetch Metadata の検証**。要求のオリジンと、ブラウザが送る送信元情報を照合する。[OWASP の検証条件](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html#fetch-metadata-headers) | 許可外のオリジンから来る書き込み | 許可したオリジン上で実行された不正なコードからの要求 | 許可するオリジン、ヘッダー欠落時の扱い |
| **CSRF トークン**。セッションに結び付く値を要求に明示して照合する。[OWASP のトークン方式](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html#synchronizer-token-pattern) | Cookie だけが送られ、対応するトークンを持たない書き込み | 正規画面上でトークンを使える不正なコード | 画面への配布と書き込み入口での照合 |
| **SameSite Cookie**。別サイトからの要求に Cookie を自動送信する条件を制限する。[Cookie の属性](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Set-Cookie) | 属性で許可されていないクロスサイト要求への Cookie 添付 | 同じサイト内の別オリジンからの要求 | 外部からの遷移、ログインのリダイレクト、埋め込みとの互換性 |

**最小の設定**　Origin・Fetch Metadata と CSRF トークンは [書き込みの構成](../../configure-security-controls/SKILL.md#頼む言葉から引く)の「Cookie を伴う書き込みは、原則 Origin の完全一致を求める」、SameSite は [構成の選択](../../configure-security-controls/SKILL.md#強制する場所から構成を選ぶ)の「ブラウザ」の「セッションはサーバーで失効させる」を使う。

**効いていない時**　`GET` で状態が変わる経路、`same-site` だけで許す信頼外のサブドメイン、検証用ヘッダーがすべて欠落すると通る経路が残る。

## 実際の応答が仕様と守りの設定に合うか知りたい

合成データを使う検査環境で実行した操作について、応答や副作用が認可条件・API 仕様・ブラウザ設定から外れたときに検出する。

**選び方**

- 業務上許される操作と拒否時の結果が分かっているなら、権限行列の統合テスト。
- ブラウザの Cookie や CSP の実挙動を知りたいなら、Playwright。
- OpenAPI の例と実応答を継続して比べるなら、Schemathesis の例を使う検査。
- 通常の操作で得た応答に既知の設定不備がないか広く見たいなら、ZAP の受動検査。
- 権限行列と仕様の照合は補い合う。同じ応答の CSP の有無だけを Playwright と ZAP の両方で見ると重なる。

**迷ったら**　重要な一操作を選び、権限行列に許可時の応答と拒否時に保存状態が変わらないことを書く。

| 選択肢 | 見つける・止めるもの | 見つけられないもの | 引き受けるもの |
|---|---|---|---|
| **権限行列の統合テスト**。許可した主体・操作・対象・状態の組を実入口で照合する。[OWASP の認可回帰テスト](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Regression_Testing_Cheat_Sheet.html) | 許可外の本文・件数の返却、拒否時に発生した書き込み・送信 | 行列に含まない業務操作や役割 | 合成データ、許可と拒否それぞれの期待結果 |
| **Playwright**。実ブラウザを操作するテストツール。[設定](https://playwright.dev/docs/test-use-options)・[応答の API](https://playwright.dev/docs/api/class-response) | Cookie・ヘッダー・画面遷移が期待した挙動と異なること | 通っていない画面やブラウザの挙動 | テスト環境の配信経路、ブラウザの維持 |
| **Schemathesis**。OpenAPI の例と応答を照合できるテストツール。[CLI](https://schemathesis.readthedocs.io/en/stable/reference/cli/) | ステータス、Content-Type、応答スキーマの仕様との不一致 | 仕様や例にない業務条件、テナントの越権 | OpenAPI と例の更新、対象 API の認証 |
| **ZAP の受動検査**。通常の操作で観測した HTTP 通信を点検するプロキシ。[受動検査の設定](https://www.zaproxy.org/docs/desktop/addons/passive-scanner/job-pscanconf/)・[CSP の規則](https://www.zaproxy.org/docs/alerts/10038/) | 観測した応答の CSP 欠落など、既知の設定不備 | 未観測の応答や案件固有の業務の許可条件 | 観測範囲と、所見やログの保管 |

**最小の設定**　対象と停止条件は [点検の選択](../../assess-security-controls/SKILL.md#確かめたいことから選ぶ)の「動かして本当に守れているか試して」を使う。

- 権限行列は「点検の選択」の「誰に何が見えるか抜けなく確かめて」を使い、実際の HTTP エンドポイントを通して許可・拒否を照合する。
- Playwright は `use.baseURL: 'http://127.0.0.1:8080'` とし、ログイン後のページ応答で `response.headerValue('content-security-policy')` を取得して期待値と比べる。
- Schemathesis は合成環境の正常例だけを入れた定義で `st run /fixture/openapi.yaml --url http://127.0.0.1:8080 --phases examples --checks status_code_conformance,content_type_conformance,response_schema_conformance`。
- ZAP は合成環境を対象範囲に登録し、`passiveScan-config` の `parameters.scanOnlyInScope: true`、`rules: [{ id: 10038, threshold: Medium }]` を設定する。通常の検査操作で観測した応答の受動検査結果を使う。

**効いていない時**　認証後の判定に届かない、対象データがない、古い仕様や例なしの操作を使う、CDN に相当する配信経路を通らない場合は、結果が空でも安全とは判定できない。

public リポジトリの CI ログは公開情報として扱い、合成データで得た判定と件数だけを残す。private でもログには閲覧者がいるため、トークンや実利用者の通信は出力せず、詳細な所見の閲覧先を絞る。[GitHub Actions のログの閲覧権限](https://docs.github.com/en/rest/actions/workflow-runs#download-workflow-run-logs)
