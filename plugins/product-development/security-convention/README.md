# security-convention

**許したことだけができる形に作り、外れたら分かるようにする。** データの開示・変更・公開が確定する場所で許可を強制し、実行主体からその設定を変える権限を外す。[コンセプト](コンセプト.md)

## 頼めること

| 頼む言葉 | 渡すもの | 得られるもの |
|---|---|---|
| 「外の PR から公開の鍵を守って」 | CI、公開先、許す配布の条件 | [configure-security-controls](skills/configure-security-controls/SKILL.md) が層ごとのあるべき構成、適用した設定、確認結果を返す |
| 「この DB の接続と権限を点検して」 | 対象環境、構成、許す接続と操作 | [assess-security-controls](skills/assess-security-controls/SKILL.md) があるべき構成との差、証拠、直す場所を返す。[PostgreSQL 検査](skills/assess-security-controls/references/data-store.md#postgresql-の検査) は項目ごとの照合数・違反・未確認を出す |
| 「秘密の混入を PR で止めて」 | 検査対象と変更を止める段 | [automate-security-checks](skills/automate-security-checks/SKILL.md) が必須検査、違反と検査失敗の判定、日々の検査の通知先を設定する |

新規構成は `configure-security-controls` の最初の一日から始める。三つの入口はそれぞれ単独で使える。製品が提供する AI の操作と、製品の CI で起動する AI の権限を扱う。開発端末全体の設定は端末の管理者が持つ。

## ほかの plugin と組み合わせる

| plugin | 受け取るもの | 渡すもの | 無いとき |
|---|---|---|---|
| [security-design](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/security-design/README.md) | 許さない損失、経路、強制点、観測条件 | 組み込んだ守り、設計との食い違い、未確認の経路 | 損失と許す操作を依頼と実設定から取る |
| [development-core](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/development-core/README.md) | 必須検査を止める段、日々の検査、結果を受け取る条件 | 守りを確かめる検査、違反と検査不能の結果 | 導入先の CI の責任者に停止条件を確認する |
| [go-convention](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/go-convention/README.md)、[react-convention](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/react-convention/README.md) | 言語固有の実装と検査が覆う範囲 | 複数言語・複数成果物にまたがる対象、足りない証拠 | 既存の言語別 CI と成果物を照合する |
| [technical-design](https://github.com/naaaa0nn/harness-pluginsv2/blob/main/plugins/product-development/technical-design/README.md) | 構成と実効権限、Terraform の適用を止める検査 | IaC の外も含む適用後の強制点と未確認の構成 | 実設定を読み、証拠を取得できない構成は未確認にする |

## 導入

[導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、plugin 名に `security-convention` を指定する。Claude Code と Codex で三つの公開 skill を使える。
