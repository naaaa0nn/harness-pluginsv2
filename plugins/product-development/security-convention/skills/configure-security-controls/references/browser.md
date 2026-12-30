# ブラウザ

**ブラウザには失効可能なセッション Cookie を渡し、表示するデータをコードとして実行させない。**

## OAuth のトークンはサーバーに置く

同一オリジンの BFF を OAuth クライアントにし、アクセストークンと更新トークンをサーバーに保持する。既存 IdP の OIDC Authorization Code と PKCE（`S256`）を使う。issuer と redirect URI を固定し、ブラウザに結び付けた単回の `state`・`nonce`・PKCE verifier を照合する。ID Token の署名・issuer・audience・期限を検証する。BFF が必要だが、ブラウザのコードから委任トークンを直接取得する経路を作らずに済む。[OpenID Connect Core](https://openid.net/specs/openid-connect-core-1_0.html#CodeFlowAuth)

## セッションはサーバーで失効させる

```http
Set-Cookie: __Host-expense_session=example; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age=28800
Set-Cookie: __Host-expense_oidc=example; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=300
```

通常のセッション ID はログインと再認証で再発行して旧 ID を失効させる。OIDC の GET コールバックには別の短命 Cookie を使い、OIDC 取引の消費時にその Cookie を削除する。上の値は例示で、`Domain` は付けない。サーバーは要求ごとに失効・絶対期限・無操作期限を判定し、ストリームにも失効を反映する。ログアウトではサーバーのセッションを失効させ、同名・同じ Path の Cookie を消す。セッションストアの障害時は保護操作を止める。外部リンクからサインイン済み画面を直接開く必要があれば、次節の CSRF 対策を保ったままセッション Cookie の `SameSite` を `Lax` にする。[Cookie の属性](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Set-Cookie)

## Cookie を伴う書き込みは、原則 Origin の完全一致を求める

状態を変更する Cookie 認証付きの要求では、要求の `Origin` がちょうど一つあり、その値が設定済みの HTTPS オリジンのうち一つだけと完全一致することを必須にする。比較先を `Host` や転送ヘッダーから組み立てない。GET に業務の書き込みを置かない。これで同一サイト内の別オリジンから保護対象の更新が成立する経路も塞ぐ。

`Origin` を送れないクライアントが業務上必要なら、セッションに結び付いた CSRF トークンを必須にする。Go の `CrossOriginProtection` は `Origin` と `Sec-Fetch-Site` が両方ない要求を通すため、欠落を拒む構成では明示して拒否する。別オリジン UI が要るなら CORS の応答に許可したオリジンを返し、資格情報を許す応答は `Access-Control-Allow-Credentials: true` と `Vary: Origin` を付ける。書き込みの許可はサーバーの入口でも強制する。[Go の CrossOriginProtection](https://pkg.go.dev/net/http#CrossOriginProtection)

## 表示データをコードとして実行させない

領収書の入力をテキストとして描画する。例えば React では `<p>{receipt.merchantName}</p>` を使う。CSP の強制モードでスクリプトの実行を制限し、サーバーが動的 HTML を返すときは、応答ごとに128ビット以上の乱数を生成して、CSP ヘッダーと実行を許可する `script` 要素に同じ nonce を設定する。

```http
Content-Security-Policy: default-src 'none'; script-src 'nonce-<response-nonce>'; style-src 'self'; img-src 'self'; connect-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'; require-trusted-types-for 'script'; trusted-types 'none'
```

例は同一オリジンの CSS・画像・API を想定する。静的 HTML なら固定スクリプトのハッシュを使う。HTML 入力が業務上必須なら、許可した要素・属性へサニタイズし、対応する DOM 操作だけに名前付きの Trusted Types ポリシーを認める。Trusted Types の適用はブラウザの対応範囲で扱う。[CSP Level 3](https://www.w3.org/TR/CSP3/)

## 端末の永続領域には、非機密の表示設定だけを残す

ブラウザの永続領域は非機密の表示設定に限る。個別の HTML・API・添付は `Cache-Control: no-store` を返し、Service Worker の Cache API にも保存しない。ログアウトやアカウント切替時は画面のメモリ上のデータを捨てる。回復用の下書きはサーバーで認可して保存する。オフライン利用を必須にする場合は、管理対象端末・保存期間・紛失時に残るデータを業務の責任者と決める。
