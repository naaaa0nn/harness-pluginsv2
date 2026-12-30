# 実行環境

**信頼しない入力を扱う処理には、その処理が要るファイル・資源・実行権限だけを渡す。** 領収書の変換処理は、対象ファイル一つを受け取って動く。業務 DB やストレージの資格情報を渡さない。

## 非 root で動かし、書き込み先を絞る

Kubernetes では namespace の `pod-security.kubernetes.io/enforce: restricted` を設定し、ホストのファイルやソケットをマウントしない。書き込み可能な一時領域、ルートの読み取り専用化、必要な実行権限を Pod の設定で明示する。[Pod Security Standards](https://kubernetes.io/docs/concepts/security/pod-security-standards/)

```yaml
automountServiceAccountToken: false
securityContext: {runAsNonRoot: true, runAsUser: 10001, fsGroup: 10001, seccompProfile: {type: RuntimeDefault}}
containers:
  - name: receipt-parser
    image: registry.example.test/receipt-parser@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
    securityContext:
      readOnlyRootFilesystem: true
      allowPrivilegeEscalation: false
      capabilities: {drop: [ALL]}
    resources: {limits: {memory: 256Mi}}
    volumeMounts: [{name: scratch, mountPath: /tmp}]
volumes: [{name: scratch, emptyDir: {medium: Memory, sizeLimit: 128Mi}}]
```

tmpfs への書き込みもコンテナのメモリを消費する。再実行に要る状態は別の永続ストアに置く。

共有カーネルの影響を引き受けられない処理は、対応するサンドボックスランタイムか専用 VM に移行する。制限の変更権限はワークロードに持たせない。接続の制限は[通信](network.md)で設定する。

## 秘密は、要る処理にだけ読み取り専用で渡す

実行 ID の短命な資格情報を優先し、相手が鍵しか受け付けない場合は、その鍵を、[割り当てられた実行 ID](identity.md#短命の資格情報を優先し漏えい時は発行と利用を別々に止める)で動く処理にだけ読み取り専用で渡す。例として Cloud Run では連携コンテナだけに `volumeMounts` を置き、`volumes[].secret` に対象の Secret Manager の秘密を指定する。他のコンテナや CI、イメージ、診断出力に値が届かない形にする。ファイルの再読込と旧値の失効を運用に含める。[Cloud Run の秘密の渡し方](https://docs.cloud.google.com/run/docs/configuring/services/secrets)
