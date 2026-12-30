# GitHub の設定変更と例外の使用を収集する

**監査ログと webhook で変更を受け取り、定期照合で現在の設定との差を見つける。** 収集を置く場所は [変更と配備の監視](../SKILL.md#変更と配備の監視)、通知は [通知と試験](../SKILL.md#差分と例外を通知し収集停止時も届くか試す) に従う。

## 監査ログで、保護設定・例外・runner 登録を追う

`repository_ruleset` の作成・更新・削除、ブランチ保護の `protected_branch.policy_override`、runner の登録（`org.register_self_hosted_runner`、`repo.register_self_hosted_runner`）を収集する。利用できれば Rule Suites API の `rule_suite_result=bypass` も取得する。 [監査イベント](https://docs.github.com/en/organizations/keeping-your-organization-secure/managing-security-settings-for-your-organization/audit-log-events-for-your-organization)・[Rule Suites API](https://docs.github.com/en/rest/repos/rule-suites)

例外を実行する仕組みから commit にひも付く使用記録も取る。bypass モードが `exempt` の場合、bypass の監査記録が作られない。 [bypass モード](https://docs.github.com/en/rest/repos/rules)

## webhook で、ruleset と配備鍵の変更を受け取る

`repository_ruleset` と `deploy_key` を購読し、署名を検証する。配送 ID で重複を除き、失敗や欠落は監査ログか定期照合で補う。 [Webhook イベント](https://docs.github.com/en/webhooks/webhook-events-and-payloads)・[署名検証](https://docs.github.com/en/webhooks/using-webhooks/validating-webhook-deliveries)

## 現在の設定を、承認済みの一覧と定期照合する

適用中の ruleset・Environment・OIDC 信頼条件・鍵・runner を、別に保存した承認済みの一覧と照合する。GitHub では `GET /repos/{owner}/{repo}/rulesets`、`GET /repos/{owner}/{repo}/environments`、`GET /repos/{owner}/{repo}/keys`、`GET /repos/{owner}/{repo}/actions/runners` を使う。組織の runner は組織の一覧も取得する。 [Rules API](https://docs.github.com/en/rest/repos/rules)・[Environment API](https://docs.github.com/en/rest/deployments/environments)・[Deploy key API](https://docs.github.com/en/rest/deploy-keys/deploy-keys)・[Runner API](https://docs.github.com/en/rest/actions/self-hosted-runners)
