# 通信

**各区間で許可した接続だけを通し、相手を認証する。** 公開入口を絞り、背後の API と DB も独立して接続を制限する。

## 公開入口を絞り、API まで TLS で検証する

領収書の公開入口は 443 に絞り、内部 API の 8443 は入口からだけ許す。TLS 終端の背後にも領収書が流れる。入口から API まで TLS を使い、専用 CA とサービス名を検証する。API が呼び出し元のワークロードも認証する必要があれば、API 側で mTLS を強制する。既存のロードバランサーやメッシュは、ここまでに示したポートと接続元の制限、TLS 検証、必要な場合の mTLS を強制できれば使う。引き受けるのは内部証明書と CA の更新である。

```nginx
location / {
    proxy_pass https://receipt-api.expense.svc.cluster.local:8443;
    proxy_ssl_protocols TLSv1.2 TLSv1.3;
    proxy_ssl_verify on;
    proxy_ssl_server_name on;
    proxy_ssl_trusted_certificate /etc/nginx/tls/internal-ca.pem;
}
```

## DB は非公開にし、送信元を絞って TLS でつなぐ

PostgreSQL は非公開とし、実行・管理の送信元だけに DB ポートを開く。自前運用は `ssl=on`、`ssl_min_protocol_version='TLSv1.2'` と認証付きの `hostssl` 行を使い、残りの TCP を拒否する。RDS では `PubliclyAccessible: false` と `rds.force_ssl=1` を指定する。libpq は `sslmode=verify-full` と信頼する CA を設定し、証明書にある正式ホスト名で接続する。接続の暗号化方式を TLS に限定する場合は `gssencmode=disable` も指定する。[libpq の証明書検証](https://www.postgresql.org/docs/18/libpq-ssl.html)

## 基盤の通信は既定で拒否する

基盤で通信を既定拒否し、処理別に送信元・宛先・ポートを追加する。Kubernetes では NetworkPolicy 対応 CNI を使い、対象 namespace の `podSelector: {}` に `policyTypes: [Ingress, Egress]` を置く。API は入口からの 8443、DB への 5432、管理下の DNS への必要な通信だけを別ポリシーで許す。namespace と Pod の双方を絞る場合は、一つの peer に両 selector を置く。ポリシーやラベルを変える権限は基盤管理者に持たせる。[Kubernetes NetworkPolicy](https://kubernetes.io/docs/concepts/services-networking/network-policies/)

## 外部取得は、許可した宛先に限る

アプリは外部取得が必要な場合に、許可された連携先 ID から固定 HTTPS URL を選ぶ。未知の ID とリダイレクトを拒否し、取得量と期限を制限する。外部連携するプロセスにだけ、宛先の名前・解決後の IP・ポートを制限するプロキシを使わせる。直接通信は IPv4・IPv6 とも閉じ、DNS も管理下のリゾルバーに限る。固定の私設サービスだけなら宛先とポートを指定するファイアウォールで足りる。

利用者指定の URL が業務上必須なら、資格情報のない専用取得プロセスに分ける。HTTPS と許可ポートに限り、解決した全 IP が許可範囲か判定し、許可した IP に接続を固定して元のホスト名で TLS を検証する。内部・予約済みアドレスは拒み、リダイレクトは既定で止める。リダイレクトが必要な場合も、専用取得プロセスはリダイレクト先を上記と同じ条件で判定する。連携先の変更に設定更新が要ることを引き受ける。[OWASP の SSRF 防御](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html)
