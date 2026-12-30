# 権限と経路の誤りを見つける段と手段

最小権限の違反、DB のロールの誤り、外への公開を、どの段で何を使って見つけるかを選ぶ。判断の基準は[権限と公開の確認](../SKILL.md#権限と公開の確認)にある。ツールの名前は例であり、導入先に同じ問いへ答える検査があれば、それを使う。

設計から、許す組と許さない組を主体、操作、対象で書き出し、許可が変わる状態と期間（移行の間だけ、緊急対応の間だけなど）を添える。どの段でも、今の状態の一覧と照合し、期間が終われば、その許可が残っていないことも確かめる。

## 段ごとに分かることと分からないこと

| 段 | 使うもの | 分かること | 分からないこと |
|---|---|---|---|
| HCL | 静的解析（Trivy、Checkov など）とモックテスト | 書かれた設定が、公開の禁止や過剰な権限を持つロールの禁止などの規則に反しないか | 変数やデータソースで決まる値、規則に書いていない違反、実効権限 |
| plan の JSON | 許さない組を書いた規則（OPA、Conftest など）と、抽出した関係の照合。AWS では IAM ポリシーの自動推論も使う | 変更後の値が規則に反しないか、抽出した権限借用の連鎖で、許さない組に到達しないか。自動推論では、一つのポリシーが許しうる範囲 | 未確定の値、Terraform の管理外にある割り当て、plan に出ないポリシーと合成した実効権限 |
| 検証環境へ適用した後 | 実際の設定を読む権限と経路の分析、[ネガティブテスト](#ネガティブテスト) | ポリシーを合成した結果と、試した操作が実際に拒否されること | 試していない組、分析の対象外の設定、本番だけにある割り当てと組織のポリシー |
| 本番 | 外部公開、実効権限、未使用の権限、ドリフトの継続監視 | 本番だけの差と、適用後に起きた変更 | 検知までの間に使われたかどうか。それはアクセスログで調べる |

plan からポリシーと関係を抽出し、規則や自動推論にかけ、違反する組を具体的に示すところまで、エージェントが行う。抽出は手作業で転記せず、スクリプトで行う。解析できない条件と外部のポリシーは「許可あり」とみなし、その件数を示す。

HCL、plan、使い捨ての DB の検査は、[守りを一つ壊すと失敗すること](verification.md#検査が違反を検出することの確認)を確かめてから使う。実環境を読む分析には変異を入れず、許可した組が結果に現れることで、対象を読めていると確かめる。

クラウドの API を使う検査は、plan の段でも[実環境の操作](../SKILL.md#実環境に触れる操作は許可を得てから行う)に当たる。

## AWS

**plan の段で、IAM ポリシーに IAM Access Analyzer の custom policy checks を使う。** [自動推論で判定する](https://aws.amazon.com/about-aws/whats-new/2023/11/iam-access-analyzer-custom-policy-check)ため、条件、否定、ワイルドカードの組み合わせも調べられる。

| 問い | 検査 | 読み方 |
|---|---|---|
| 許す上限を超えないか | [`CheckNoNewAccess`](https://docs.aws.amazon.com/access-analyzer/latest/APIReference/API_CheckNoNewAccess.html) | 比較の相手に、許す上限を書いたポリシーを渡す。今のポリシーを渡すと差分しか分からず、もともと過剰な権限でも合格する |
| 許さない操作が入っていないか | [`CheckAccessNotGranted`](https://docs.aws.amazon.com/access-analyzer/latest/APIReference/API_CheckAccessNotGranted.html) | `PASS` は許していないこと、`FAIL` は許す可能性があることを示す |
| リソースのポリシーが公開を許さないか | [`CheckNoPublicAccess`](https://docs.aws.amazon.com/IAM/latest/UserGuide/access-analyzer-custom-policy-checks.html) | 対応するリソースの種類に限る |

判定するのは渡したポリシーだけである。適用後は、[内部アクセスの分析](https://docs.aws.amazon.com/IAM/latest/UserGuide/access-analyzer-concepts.html#access-analyzer-concepts-internal)で SCP、RCP、permissions boundary と合成した結果を、外部アクセスの分析で信頼する範囲の外への共有を調べる。

経路は [Network Access Analyzer](https://docs.aws.amazon.com/vpc/latest/network-access-analyzer/how-network-access-analyzer-works.html) で、許さない経路の条件を書いて探す。見つかった経路は代表例であり、全件ではない。IPv6 と、別のアカウントや Region を通る経路は対象外なので、該当する構成では「検出なし」を証拠にしない。

## Google Cloud

**IAM Deny と Principal Access Boundary で上限を強制し、適用後の確認を重視する。** plan の IAM ポリシーを AWS と同じ強さで自動推論する公式製品は、確認できていない。plan の段では、ロールを権限に展開し、サービスアカウントの権限借用もたどって、許さない組を照合する。権限借用には、トークンを発行する権限だけでなく、鍵を作成する権限と、`actAs` を持つ主体がコードをデプロイできる場合も含める。`roles/editor` は後の二つを含み、`projectEditor` を通じてバケットの中身も読めることがある。

- **上限が効く権限かを確かめる。** [IAM Deny で拒否できる権限](https://docs.cloud.google.com/iam/docs/deny-overview)も、[Principal Access Boundary が止める権限](https://docs.cloud.google.com/iam/docs/principal-access-boundary-policies)も一部に限られる。対象外の権限は、許可の割り当てを絞るしかない。
- **適用後は、二つの分析を組み合わせる。** [Policy Analyzer](https://docs.cloud.google.com/policy-intelligence/docs/policy-analyzer-overview) は許可を持つ主体を広く探せるが、Deny と Principal Access Boundary を考慮しない。許さない組は、それらも評価する [Policy Troubleshooter](https://docs.cloud.google.com/policy-intelligence/docs/troubleshoot-access) で一組ずつ判定する。
- **[Policy Simulator](https://docs.cloud.google.com/policy-intelligence/docs/iam-simulator-overview) の「変化なし」を、最小権限の証拠にしない。** 過去のアクセスを再生する検査なので、使われていない過剰な権限は現れない。今の利用を壊さないかを調べるために使う。
- **経路は [Connectivity Tests](https://docs.cloud.google.com/network-intelligence-center/docs/connectivity-tests/concepts/overview) で、許さない送信元と宛先の組ごとに調べる。** 指定しなかった組については何も分からない。

## DB のロールと権限

クラウドの IAM の分析では、DB の中の `GRANT` や行レベルセキュリティ（RLS）を確かめられない。**使い捨ての DB に、本番と同じ migration と権限の設定を適用し、全ロールと全対象の組を設計の一覧と照合し、許さない操作が拒否されることを試す。** ローカルに置けば、クラウドに触れずに確かめられる。

PostgreSQL では、次の経路を照合に含める。`GRANT` 文を読むだけでは見落とす。

- **ロールの継承と切り替え**：[`pg_has_role`](https://www.postgresql.org/docs/current/functions-info.html) の `USAGE` と `SET` を分けて調べる。`SET ROLE` で切り替えた先の権限も、もとのロールが届く範囲に入れる。
- **RLS をバイパスする主体**：[superuser、`BYPASSRLS` を持つロール、`FORCE ROW LEVEL SECURITY` の無い表の所有者](https://www.postgresql.org/docs/current/ddl-rowsecurity.html)を調べる。`SECURITY DEFINER` の関数は、所有者の権限で動く。
- **`PUBLIC`、列単位の権限、定義済みロール**：表への権限だけを数えると漏れる。
- **これから作る対象**：[デフォルト権限は、対象を作るロールごとに決まる](https://www.postgresql.org/docs/current/sql-alterdefaultprivileges.html)。migration を実行するロールで新しい表を一つ作り、その権限も照合する。

マネージド DB が用意する管理用ロールと、クラウドの IAM による DB 認証は、使い捨ての DB に現れない。検証環境の DB で同じ照合を行うまで、未確認とする。別の表を読む RLS ポリシーは、並行する更新と競合すると古い権限で判定することがあるため、並行実行のテストも行う。

## ネガティブテスト

分析の対象外の設定があると、設定の分析は誤った結果を返す。取り返せない損失につながる操作は、実際の主体の権限で試し、拒否された記録を残す。

- **許した操作の成功と対にする。** 同じ主体と接続で許した操作が成功しなければ、拒否の原因が認証や接続の失敗でないと言えない。エラーが権限の不足を示すことも確かめる。
- **失ってよい対象で試す。** 権限の設定が誤っていれば、その操作は実行される。検証環境に専用の対象を置き、本番では試さない。
- **権限を外した直後の結果で判定しない。** [権限の変更は結果整合である](https://docs.cloud.google.com/iam/docs/access-change-propagation)ため、反映を待って再試行する。
