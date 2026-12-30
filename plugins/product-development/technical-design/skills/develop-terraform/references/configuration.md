# Terraform の構成と state

適用先を取り違えないよう、root module のディレクトリと backend を環境ごとに分ける方法を推奨する。本番の書き込み権限は[ほかの環境と分離する](#state-の保護と復旧)。

## 環境ごとに、state と運用権限を分ける

環境ごとの backend と設定値を同じ root module に置く。別々に指定すると、開発の設定値を本番の backend に対して適用するなど、組み合わせを取り違えるおそれがある。適用は root module ごとに行う。環境間で共有するネットワークなどを独立して変更するなら、専用の root module と state を用意する。

開発と本番はそれぞれの root module から、共通のネットワーク module を呼び出す。

```text
infrastructure/
├── environments/
│   ├── development/     開発の root module と backend 設定
│   └── production/      本番の root module と backend 設定
└── modules/
    └── network/         両環境から呼ぶ child module
```

Terraform CLI の workspace の切り替えだけでは、本番の state と実リソースへの書き込み権限を分離できない。既に CLI workspace を使っている場合は、構成を変える前に、認証方法とアクセス制御を確認する。権限が分離されていなければ、開発用の実行主体が本番 state を上書きしたり本番リソースを削除したりできる条件などを示す。分離方法は運用責任者が決める。

HCP Terraform や Terraform Enterprise で環境ごとの workspace に state と運用権限を分離済みなら、環境別のディレクトリを追加する必要はない。

| 選定に関わる製品仕様 | 確認先 |
|---|---|
| 公式の構成例は、環境別ディレクトリと state を推奨する。HCP Terraform と Terraform Enterprise では、環境別の workspace を推奨する | [環境の構成](https://developer.hashicorp.com/terraform/language/style#multiple-environments) |
| Terraform CLI の workspace は同じ backend を使う。workspace の切り替えだけでは、独立した認証とアクセス制御を構成できない | [CLI workspace](https://developer.hashicorp.com/terraform/cli/workspaces#when-not-to-use-multiple-workspaces) |

### module と入力変数は、要る時だけ足す

| 追加するもの | 推奨する構成 | 追加する条件 |
|---|---|---|
| child module | 再利用しない構成は root module に書く。単一リソースを包むだけの module を作ると、引数と参照先が増える | 同じ保証を複数の root module で維持する、または複数リソースを独立したテストの単位にする |
| 入力変数 | 固定値はリソースに書き、同じ意味の値を複数箇所で参照する場合は `locals` に置く。入力変数が増えるほど呼び出し側が決める項目も増える | 環境や module の呼び出しごとに変わり、呼び出し側に選択を委ねる値がある |
| 環境の分岐 | 環境差は root module の値や呼び出しに示す。共有 module 内で環境名による分岐を作ると、本番の呼び出しに開発向けの分岐が適用され、保持期間などの保証を破っても呼び出し元の設定から気づけない | バックアップの有無など、構成として独立した選択肢があり、各選択の保証を検査できる。環境名に依存しない入力として表す |

## CLI、provider、module、検査ツールを固定する

**確認時と違う CLI や provider を使うと、同じコードでも plan が変わりうる。** 手元と CI で Terraform CLI を揃え、root module に `required_version` と `required_providers` を宣言する。root module ごとの `.terraform.lock.hcl` を管理し、CI でも使う。外部 module は registry では version の完全一致、Git では commit で固定する。更新時は依存関係の差分と plan を確認する。

**検査ツールも、CI で認証情報にアクセスできる依存として固定する。** 配布元が改ざんされると、検査の job が持つ認証情報や plan を読まれる。

配布する child module が CLI や provider を一つの version に固定すると、呼び出し側で他の module の条件と両立せず、共通の version を選べないことがある。child module には互換性の制約を書き、具体的な version は root module で選ぶ。

| 固定する対象 | 固定方法と製品仕様 |
|---|---|
| CLI と外部 module の指定 | `required_version` は実行する CLI が制約に合うかを検査する。registry の module は `version`、Git の module は `source` の `ref` で指定する。[依存の固定](https://developer.hashicorp.com/terraform/language/style#version-pinning)、[Git の module source](https://developer.hashicorp.com/terraform/language/modules/configuration#install-a-specific-version-of-the-module) |
| provider の実際の選択 | `.terraform.lock.hcl` が provider の version とチェックサムを記録する。外部 module の選択は記録しない。[依存関係の lock ファイル](https://developer.hashicorp.com/terraform/language/files/dependency-lock) |
| CI で使う検査ツール | 参照先を変更できるタグではなく、GitHub Actions の action は commit SHA、コンテナイメージは digest で指定する。直接取得する実行ファイルは、記録したチェックサムと照合する。[action の固定](https://docs.github.com/en/actions/reference/security/secure-use#using-third-party-actions) |

## state の保護と復旧

state の更新が競合するか、コードと実リソースの対応を失うと、稼働中のリソースを再作成しうる。読み取り権限が広いと state の秘密値が漏れるおそれもある。**state は同時に書き込めないようにし、アクセスを制限し、復元できるようにする。**

- **共同で管理する state は、ロックと世代復元を使える共有 backend に保管する。** その backend が壊れると、復旧に使う state も失うため、backend 自体を同じ state で管理しない。
- **読み取り権限も必要な主体に絞る。** backend と provider の認証情報はコードや backend 引数に埋め込まず、対象が提供する認証手段で実行時に渡す。state、バックアップ、保存した plan、その JSON、秘密値を含む入力はリポジトリや公開ログに出さない。
- **本番の state と実リソースへの書き込み権限は、ほかの環境から必ず分ける。** 開発用の実行主体が適用先を取り違えると、本番を変更できてしまうためである。backend と provider の両方で分離を確かめる。

### S3 と GCS で、ロックと世代復元を設定する

ロックと世代復元の設定は backend ごとに違う。backend を替えたら、ロックと世代復元の両方を確認する。

| backend | 推奨するロック設定 | 推奨する世代復元の設定 |
|---|---|---|
| S3 | Terraform 1.10 以降で `use_lockfile = true` を明示する。DynamoDB ロックは非推奨で、旧 CLI が残る移行期間は併用できる。[S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3#state-locking)・[Terraform 1.10 の変更](https://github.com/hashicorp/terraform/releases/tag/v1.10.0) | バケットで S3 Versioning を有効にし、state オブジェクトの前の version を復元できるようにする。[S3 Versioning](https://docs.aws.amazon.com/AmazonS3/latest/userguide/Versioning.html) |
| GCS | `gcs` backend の組み込みロックを使う。[GCS backend](https://developer.hashicorp.com/terraform/language/backend/gcs) | バケットで Object Versioning を有効にし、state オブジェクトの前の世代を復元できるようにする。[Object Versioning](https://docs.cloud.google.com/storage/docs/object-versioning) |

### 秘密値が state に残るかを、機能ごとに確かめる

| 秘密値に関わる機能 | 保存の有無と対応 version |
|---|---|
| `sensitive` | 通常の表示を隠す機能であり、state や保存した plan には値が残りうる。[秘密値の扱い](https://developer.hashicorp.com/terraform/language/manage-sensitive-data) |
| `ephemeral`、write-only 引数 | 値を state と plan に保存せず、`ephemeral` は Terraform 1.10 以降、write-only 引数は 1.11 以降で使える。対象の provider の version で対応する引数やリソースを確かめ、対応しなければ Terraform の外で秘密値を渡す。[機能ごとの要件](https://developer.hashicorp.com/terraform/language/manage-sensitive-data#requirements) |

### state が破損したら、適用を止めて戻す

破損した state のまま適用すると、稼働中の資源を再作成しうる。書き込みを止め、[操作ごとの許可](../SKILL.md#実環境に触れる操作は許可を得てから行う)を得て、対象 backend と復元する世代を照合する。state は最後の正常な世代に戻し、コードは対象環境へ最後に適用した commit を使う。復元した世代より後に作成され、現在も管理対象のリソースは、対応する `resource` ブロックと実リソースを照合してから `import` する。全体 plan を確認し、意図しない作成・変更・削除がなければ適用を再開する。既存環境の plan に大量の作成が出たら、環境・backend・state の取り違えを調べる。

### 保存に失敗したら、先に state を退避する

Terraform が出力した `errored.tfstate` は秘密値を含みうるため、アクセス制限のある保管先に先に退避する。一時 runner では job の終了前に、許可された保管先へ退避できるようにしておく。

対象環境、workspace、backend と state の対応を照合し、保存エラーの原因を解消する。ロックで書き戻せない場合は、取得した処理の終了と自動解除の失敗を確かめる。許可を得てから解除する。書き戻しの許可を得て `terraform state push` で退避した state を戻し、改めて許可を得た全体 plan で実リソースと照合する。Terraform が lineage や serial の不一致で拒否した場合は、対象の取り違えや後続の書き込みを調べる。

| 操作 | 製品仕様 |
|---|---|
| 既存リソースの `import` | CLI で import するには対応する `resource` ブロックが必要で、結果は state に記録される。[既存リソースの import](https://developer.hashicorp.com/terraform/cli/import/usage) |
| backend への保存エラー | Terraform は更新済み state をローカルに書き出す。`terraform state push` は lineage の相違や backend 側の新しい serial を検出すると書き込みを拒否する。[backend の state 保存](https://developer.hashicorp.com/terraform/language/state/backends)・[state push](https://developer.hashicorp.com/terraform/cli/commands/state/push) |
