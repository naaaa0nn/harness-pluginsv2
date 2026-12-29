# Terraform の検査と実行時点

適用後の警告では、誤った変更を取り消せない。保証ごとに、違反を検出でき、損失を防げる段階で検査する。実環境の検査には[操作の許可](../SKILL.md#実環境に触れる操作は許可を得てから行う)を得る。

## 条件を検査する時点

値が分かる時点と、違反時に止める処理に合わせて検査方法を選ぶ。

| 条件 | 検査と評価時点 | 失敗したとき |
|---|---|---|
| 入力の構造と値の範囲 | `variable` の `type` で変換できない型を検出し、`validation` で許容値や範囲を検査する。判明した値を使って評価し、互換性のある型は暗黙に変換する。[型制約](https://developer.hashicorp.com/terraform/language/expressions/type-constraints)、[入力の検証](https://developer.hashicorp.com/terraform/language/validate) | 条件を満たさない入力で処理が進むのを止める |
| リソースの処理前の前提 | `precondition` を使う。plan で値が分かればその時点で、適用時に分かるなら対象を処理する前に評価する。[条件の評価順](https://developer.hashicorp.com/terraform/language/validate#order-of-validation) | plan でエラーにするか、apply で対象の処理を止める |
| リソースやデータソースの結果 | `postcondition` を使う。plan で評価できる条件はその時点で検査し、apply で判明する結果は対象の処理後に検査する。[条件の評価順](https://developer.hashicorp.com/terraform/language/validate#order-of-validation) | plan でエラーにするか、apply で対象に依存する後続処理を止める。それまでの変更は取り消されない |
| 操作を止めずに調べる稼働状況 | `check` を使う。plan・apply の終わりに確認する。[check の動作](https://developer.hashicorp.com/terraform/language/validate#checks) | 通常の plan・apply は警告を出して続行する。停止が必要な条件には `precondition` などを使う |

## 静的検査とモックテスト

クラウド認証なしで入力や構成の誤りを先に検出すると、実環境へ接続する回数を減らせる。

| 検査 | 入力と検出内容 | 認証・実行条件 |
|---|---|---|
| `terraform fmt -check -recursive` | コードの書式違反で終了コードを非ゼロにする。[fmt のフラグ](https://developer.hashicorp.com/terraform/cli/commands/fmt) | クラウド認証不要 |
| `terraform init -backend=false -lockfile=readonly` に続く `terraform validate` | lock ファイルのある CI で、root module ごとに backend を初期化せず依存関係を準備する。`validate` はコードの構文、属性、型の整合性を検査し、エラーで止まる。[init のフラグ](https://developer.hashicorp.com/terraform/cli/commands/init)、[validate の範囲](https://developer.hashicorp.com/terraform/cli/commands/validate) | 実環境のクラウド認証不要。未取得の依存関係には registry などへの接続が必要で、非公開の配布元には別途認証が要る |
| `tflint --only=terraform_unused_declarations` | コード中の未使用の宣言を検出する。Terraform 言語用の同梱ルールだけを使う。[TFLint の引数](https://github.com/terraform-linters/tflint#usage)、[未使用宣言のルール](https://github.com/terraform-linters/tflint-ruleset-terraform/blob/main/docs/rules/terraform_unused_declarations.md) | 依存コードを準備済みで、クラウドに問い合わせる plugin を設定しない実行ではクラウド認証不要 |
| `terraform test` | テストの入力とアサーションで、予定する属性や、その組み合わせを検査する。通常の plan・apply と異なり、`check` の失敗もテスト失敗になる。[テストの既定動作](https://developer.hashicorp.com/terraform/language/tests)、[provider のモック](https://developer.hashicorp.com/terraform/language/tests/mocking) | `run` の既定は apply で、実リソースを作成・削除しうる。クラウド認証なしの実行では全 `run` を `command = plan` にし、Terraform 1.7 以降のモックで全 provider 設定を置き換える |

同じコードと設定から合否が一意に決まる lint を選ぶ。書式は `fmt`、構成の整合性は `validate` に任せる。同じ違反を検出する静的検査は、規則の重複と修正指示の食い違いを避けるため一つに絞る。未使用宣言を防ぐ要件があり、同じ検査が導入済みでなければ TFLint を追加する。環境ごとの値や変更内容が判定に必要な規約は、plan の検査に置く。

## 検査が違反を検出することの確認

**検査を信じるのは、守りを一つ壊すと赤になるのを見てからである。** 緑だけでは、違反が無いのか、検査が見ていないのかを区別できない。そこで、守りごとにミューテーションテストを行う。変異を作って動かし、結果を分類するのはエージェントが行う。

1. 設定ファイル、テスト用の plan JSON、使い捨ての DB のどれかを複製し、変異を一つだけ入れる。**実環境には変異を適用しない。**
2. 狙った検査が、狙った理由で失敗することを確かめる。構文エラーや接続の失敗で止まったものは、検出に数えない。
3. 変異を戻し、成功することを確かめる。

| 壊す守り | 入れる変異の例 |
|---|---|
| 必須設定 | バックアップの保持期間を外す |
| 許可の範囲 | 操作か対象をワイルドカードに広げる。ロールを引き受けられる主体を一つ足す |
| 拒否と制限 | 拒否の文、条件、permissions boundary のどれかを一つ消す |
| 公開の制限 | 送信元を全体に広げる。公開を防ぐ設定を外す |
| DB の権限 | 許さないロールに `GRANT` を一つ足す。行レベルセキュリティを無効にする |

検査が失敗せず、生存した変異は、一つずつ原因を特定する。ミューテーションスコアだけを報告して終えない。

- **検査か、対象の抽出に漏れがある**：検査を直し、同じ変異で失敗することを確かめる。
- **別の守りが防いでいる**：どの守りかを示し、それも外した変異で失敗することを確かめる。
- **等価な変異で、許す範囲も結果も変わらない**：変わらない理由を示す。

原因を特定できなければ、その検査の検出能力は未確認である。

**適用を止める検査には、変異で job が失敗すると確かめたものだけを使う。** 違反を表示しても、終了コードが `0` なら適用は進む。Terraform Policy は、[変更履歴](https://github.com/hashicorp/terraform/blob/v1.17/CHANGELOG.md)が正式提供とし、[AWS の指針](https://docs.aws.amazon.com/prescriptive-guidance/latest/terraform-aws-provider-best-practices/security.html#enforce-policy-as-code)が beta としていて、提供段階の説明が食い違う。同じ指針は、違反があっても CLI の `apply` が変更を行う場合を挙げている。説明がそろい、違反で止まると確かめられるまで、適用を止める検査には使わない。

**違反が見つからなくても、次のどれかに当たれば合格にしない。** 適用に必須の保証なら適用を止め、ほかは未確認と記録する。

- **判定に使う値が未確定である。** `after_unknown` を調べる。ポリシーの文書に未作成のリソースの ID を埋め込むと、[plan に文書が現れず、検査がポリシーを見つけられない](https://github.com/awslabs/terraform-iam-policy-validator)ことがある。
- **検査が条件やリソースの種類を解析できない。** 解析できなかったものを一覧に出す。
- **検査が読み取った対象が 0 件である。** 読み取った件数を、対象と権限の種類ごとに出力する。合計だけでは、一部の種類を解析できていないことに気づけない。0 件の種類は、対象が無いことを plan から別に確かめられなければ失敗にする。

## plan の自動検査と未確認の報告

plan の差分が多いと、目視で削除を見落としうる。許可を得て保存した plan を `terraform show -json` で JSON に変換し、適用前に条件を検査する。`resource_changes` の `change.actions` に `delete` があれば、対象のリソースアドレスと操作を示し、人が損失と復元の可否を確認するまで止める。同じリソースの操作に作成もあれば、置換と判定する。既存のポリシー検査に組み込む。なければ、この判定から始める。

| 判定に使う出力 | 製品仕様 |
|---|---|
| `terraform show -json` の plan JSON | `after_unknown` は適用まで未確定の値を示し、`replace_paths` は置換を引き起こした属性があれば示す。JSON には秘密値が平文で含まれうる。[JSON 形式](https://developer.hashicorp.com/terraform/internals/json-format)、[show の出力](https://developer.hashicorp.com/terraform/cli/commands/show) |
| `-target` | 対象とその依存先に計画を絞る。対象外の変更やドリフトを見落とすため、復旧などの例外に限り、通常は全体 plan を使う。[対象指定](https://developer.hashicorp.com/terraform/cli/commands/plan#resource-targeting) |
| `terraform plan -detailed-exitcode` | 終了コードは `0` が差分なし、`1` がエラー、`2` が差分あり。差分ありの場合は内容をレビューする。[plan のフラグ](https://developer.hashicorp.com/terraform/cli/commands/plan#planning-options) |

plan を生成する実行主体には対象環境の権限が必要である。保存済みの plan を JSON に変換する処理には、plan 成果物の読み取りを許す。アクセスを絞った実行環境で検査し、ログや Pull Request に出すのは秘密値を除いた判定結果に限る。

**適用許可を得る前に、対象、保存済み plan、損失と復元の可否、適用に必須の保証を確認する。** 証拠が不足する間は、その適用を保留する。

**実効権限など、適用後にしか分からない保証は、隔離環境で確かめる。** 本番や共有環境に影響しない環境で、適用前の条件を満たして許可を得てから適用する。対象環境にも当てはまる証拠を適用判断に使い、対象環境の適用後も許可を得て再確認する。

管理外のリソースと、実行または評価されなかった検査も未確認と記録する。モックの成功が示すのはコードの振る舞いである。実環境での受け入れ、切り替え、復元に不足する証拠と、その取得条件を返す。

## 検査の実行時点

構成の違反は早く止め、実効権限のように適用後に分かることは許可を得て確かめる。

| 時点 | 推奨する検査 | 失敗や差分が出たとき |
|---|---|---|
| ローカル | 書式、`validate`、採用した lint、変更した保証のモックテスト | 修正して再実行する |
| Pull Request | 変更した root module と共有 module の影響先で、クラウド認証なしの検査を必須にする | 失敗の原因を直してからマージする |
| 適用前 | 対象環境を照合し、許可を得た全体 plan を保存する。自動検査と人のレビューで、削除・置換や要求された保証への影響を確認する | 不明な変更や違反があれば適用を保留する。復元できない削除には、適用許可と明示的な損失の受け入れを得る |
| 適用後 | 隔離環境と対象環境で、それぞれ許可を得て[実効権限と公開経路](permission-and-exposure.md)、影響を受ける機能を確認する | 担当者に通知し、復旧方法を選ぶ。コードをロールバックしても、消えたデータは復元できない |
| 定期 | 許可を得た `terraform plan -refresh-only` で管理対象への手動変更を検出する。別の検証環境で state とデータの復元を試す | 差分を知らせ、コードと実リソースのどちらを正とするか確認する。自動で適用しない |

### CI で実環境の plan を行う条件

**CI で実環境の plan を行う場合も、未審査コードにクラウド権限を渡さない。** Pull Request が変更した workflow や provider が runner の権限で動くと、state やクラウド API にアクセスできるためである。

実環境の plan が必要なら、通常の Pull Request の検査と別の保護された job を使う。操作の許可を得た環境と承認済みの commit に限定し、環境専用の実行主体には、対象 state の読み取り、対象リソースとデータソースの参照、必要な場合は backend のロック操作に限って権限を与える。apply の権限は別の実行主体に分ける。workflow と、provider・module・[検査ツール](configuration.md#依存関係の固定)を含む依存関係を確認できなければ、クラウド認証を渡さない。許可は定期実行にも必要である。

| CI での機能 | 製品仕様 |
|---|---|
| GitHub Actions の `pull_request_target`、`workflow_run` | 特権を持つ workflow が未審査の Pull Request のコードを checkout して実行すると、参照可能な secrets やリポジトリ権限がそのコードから使われうる。[安全な workflow の運用](https://docs.github.com/en/actions/reference/security/secure-use#mitigating-the-risks-of-untrusted-code-checkout) |
| Terraform の refresh-only モード | 実リソースとの差分をもとに state と root module の出力値の変更を計画する。`plan -refresh-only` で差分を確認できるが、適用すると state が更新される。[plan のモード](https://developer.hashicorp.com/terraform/cli/commands/plan#planning-modes) |

## 削除・置換の判定

リソースを再作成しても、元のデータや外部との接続まで復元できるとは限らない。**削除・置換は適用前に必ず確認する。**

| 消えるもの | コードから復元できるか |
|---|---|
| ステートレスなサーバー、コードにすべて記載された権限の割り当て | できる。ダウンタイムと再作成の順序だけを確かめる |
| データベース、バケットの中身、ログ、暗号鍵 | できない。鍵は、それで暗号化したデータごと失う |
| コードの外で与えた権限 | できない。別に記録された割り当てがあるかを確認する |
| 外部に登録された IP アドレス、名前、証明書 | できないことがある。相手が再登録や再発行をするまで、接続できない |

plan の削除と置換をリソースアドレスごとに確認し、どの引数が置換を引き起こすかを示す。

### 削除や置換で見落としやすい四つのケース

plan の操作名だけでは、失われるデータや権限を判断できない。

- **リソースアドレスが変わると Terraform は別のリソースとして扱う。** 名前、モジュール構成、`count` のインデックスを変えると、削除と作成が plan に現れることがある。`moved` で変更前後のアドレスを対応づけ、削除が plan に出なくなったことを確認する。
- **更新と表示されても、データが消える。** ログの保持期間の短縮や、バケットの古いオブジェクトを削除するルールの追加は、リソースを残したまま、今あるデータも消す。
- **作成と表示されても、既存の権限が外れる。** ロールのメンバー一覧やポリシー全体を管理するリソースは、該当範囲の既存の割り当てを置き換える。既存の割り当てと照合し、残すメンバーをコードに書く。`import` は既存の割り当てを state に記録するため、import 後の plan で外れるメンバーがいないことを確認する。
- **`prevent_destroy` は、リソースのブロックごと消すと効かない。** 復元できないものには、クラウド側の削除保護も付ける。管理から外すだけなら、`removed` の `lifecycle` に `destroy = false` を指定して実物を残す。

復元できない削除を見つけた場合は、適用を保留し、失われる内容と復元の可否を示す。復元を試したバックアップも同じ削除の影響を受けるか確かめる。その結果と、削除を避けて目的を達成する案を報告する。利用者が損失を明示的に受け入れ、適用を許可した場合に限り、その内容を示した plan を適用できる。

置換中に依存先や共有リソースへの接続が途切れ、許容ダウンタイムを超える場合は、影響を受ける環境や機能と、接続が途切れる工程を移行設計の担当者に示す。

| IAM リソースの動作 | 製品仕様 |
|---|---|
| `google_project_iam_binding` と `google_project_iam_policy` | binding は対象ロールのメンバー一覧を管理し、ほかのロールは保持する。policy はポリシー全体を置き換える。[Google provider の IAM リソース](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/google_project_iam) |
