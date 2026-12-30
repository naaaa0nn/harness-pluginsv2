---
name: automate-security-checks
description: 選んだ守りを必須チェックや定期検査にし、違反と検査不能を区別して報告する。「秘密の混入を PR で止めて」「配布済みの依存を毎日検査して」と頼まれたときに使う。
---

# automate-security-checks

**依頼者は、安全な変更を通し、違反と検査不能を報告して止める検査を得る。** 守りを外した場合と検査が壊れた場合を、それぞれ試す。

対象、許可条件、止める段、検査結果の受け手を受け取る。既存の検査があれば [推奨の使い方](../../internal/using-recommendations/SKILL.md)に従い、同じ証拠が取れるものを使う。言語や IaC 固有の検査は証拠に数える。実際にビルド・配布する言語、マニフェスト、成果物を分母にし、既存の検査で覆えない範囲も数える。

## 対象から検査を選ぶ

検査に使う道具の候補が必要なら、対象、止める段、送信と契約の条件を [select-security-controls](../select-security-controls/SKILL.md) に渡し、選んだ道具と必要な対象範囲を受け取る。

### 対象に合わせて検査を設定する

- [秘密の混入](references/secret-scanning.md) は、PR の履歴、作業ツリー、配布物それぞれの対象と停止条件を決める。
- [配布済みの依存](references/dependency-scanning.md) は、新しい情報で調べ直す対象、DB の鮮度、報告先を決める。
- [同種の弱点](references/semgrep.md) は、見つけた一件から、構造で一意に判定できる違反を変更ごとの検査にする。
- 守る条件や違反例が足りなければ [層ごとの点検](../assess-security-controls/SKILL.md#守りを強制する場所から引く) に対象と強制点を渡す。強制設定自体の変更が必要なら [守りの組み込み](../configure-security-controls/SKILL.md) へ条件を渡す。

## 検査結果で変更を止める

変更ごとの必須検査は、信頼済みのポリシーと期待対象を起点に実行結果を照合する。変更側には検査対象を渡す。終了コード、必要な出力の構文と内容、実際に処理した対象を合わせて判断する。実行結果を必要とする判定は検査入口の外で必須化する。日々の検査には、期限までに結果が届かない場合を含め、通知先と対応期限を持たせる。

| 入口の終了コード | 意味 |
|---|---|
| `0` | 予定した検査が完了し、違反なし |
| `10` | 検査を完了し、条件に反する証拠あり |
| `20` | 対象が足りない、未実行、取得や実行の失敗、出力が欠けた、または判定不能 |

違反と検査不能が併存したら、両方の結果を出して `20` を返す。CI には終了コードと全結果を渡す。検出済みの違反は停止対象であり、検査不能との併存で扱いは変わらない。

[検査の反例を作る原則](../../internal/verification-principles/SKILL.md)に従い、通常の変更、意味を保つ設定変更、守りを一つ外した構成、検査を一つ実行できない構成を試す。静的判定の結果と、必須チェックが変更や配布を止めた結果を記録する。必要な対象、信頼してよい入力、CI 側の実設定を確認できなければ、その範囲の強制は未確認として担当者と確認先を返す。

### Workflow YAML の検査例

[workflow の検査スクリプト](scripts/check-release-workflows.py)は Python 3 と mikefarah の `yq` v4 を使う。[JSON の設定例](scripts/release-workflows.example.json)から、実際の YAML 名、ジョブ ID、役割（`verify`・`build`・`publish`）、必須の有無、workflow とジョブそれぞれの権限上限、公開ジョブで許す Action 名を記入する。列挙しない権限の上限は `none`。公開ジョブ以外では OIDC の発行を許可できない。

信頼済みの base commit からスクリプトと設定を取り出す。候補 commit の `.github/workflows/` から、Git のツリーで確認した通常ファイルの workflow YAML と、存在する場合は同じ commit の `actions.lock` を取り出す。base のスクリプトの絶対パスを `checker`、base の設定 JSON の絶対パスを `policy`、候補のファイルを置いたディレクトリの絶対パスを `candidate` に指定する。

```sh
python3 "$checker" "$policy" "$candidate"
```

候補 commit にひも付けて検査結果と入力の一覧を保存する。公開キャッシュ、公開以外への OIDC、権限上限超過、公開で許可していない Action は `10`。設定の欠落や不正、未分類の workflow やジョブ、必須ジョブの欠落は `20`。

workflow がロックに登録されていない場合は、直接の Action 参照に完全 SHA を要求する。登録済みの場合は、`v0.0.3` の workflow 別の記録を各 `uses` と突き合わせ、対応する固定 commit・リポジトリ ID と、ロックに記録された依存関係を確認する。未登録の workflow の可変参照や、登録済み workflow の不足・古い記録は `10`。読めないロック、未対応の形式、壊れた依存関係は `20`。再利用 workflow の呼び出しは GitHub のロック対象外であり、この例では中のジョブを検査できないため、完全 SHA で呼び出していても `20` を返す。ローカル Action とコンテナ参照も検査不能とする。[GitHub の lockfile 仕様](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles)・[公式スキーマ](https://github.com/github/actions-lockfile/blob/main/schema/lockfile-v0.0.3.json)

このローカル検査で確認できるのは候補ファイル同士の整合性まで。固定 commit が配布元に存在するか、依存先の `action.yml` とロックが合うかは、信頼済みの環境で公式の `gh actions-lock --verify` を使って確かめる。実行時の強制は導入先の設定で確認し、ロックの差分をレビュー対象にする。シェルや Action 内部のキャッシュ、成果物の同一性、保護ブランチと公開先の実効設定は [点検の入口](../assess-security-controls/SKILL.md#守りを強制する場所から引く) の「ビルドと配布」で確かめる。[公式検証の範囲](https://github.com/github/gh-actions-lock/blob/main/verify/README.md#offline-check)

zizmor を使う場合は、base の設定か `--no-config` を使い、`--strict-collection` と `--no-ignores` で対象漏れと候補側からの抑制を防ぐ。SARIF は検出があっても終了コードが `0` になり得るので、出力を判定する。

### SQL 本文の組み立て

アプリや DB の中で組み立てる SQL を調べるときは [Semgrep の SQL 組み立ての規則と検出範囲](references/semgrep.md#sql-本文の組み立て) を使う。
