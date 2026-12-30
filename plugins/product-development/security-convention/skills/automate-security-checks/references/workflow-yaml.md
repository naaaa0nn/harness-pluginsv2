# workflow の権限と Action の参照を検査する

**審査済みのスクリプトと設定で、候補 commit の workflow YAML を調べる。** 終了コードの意味は [検査結果で変更を止める](../SKILL.md#検査結果で変更を止める) に従う。

[workflow の検査スクリプト](../scripts/check-release-workflows.py)は Python 3 と mikefarah の `yq` v4 を使う。[JSON の設定例](../scripts/release-workflows.example.json)に YAML 名、ジョブ ID、役割（`verify`・`build`・`publish`）、必須かどうかを記入する。workflow と各ジョブの権限上限、公開ジョブで許す Action 名を指定する。列挙しない権限の上限は `none`。OIDC の発行を許可できるのは公開ジョブだけ。

## 審査済みの定義で、候補の workflow を調べる

信頼済みの base commit からスクリプトと設定を取り出す。候補 commit からは、`.github/workflows/` の通常ファイルの workflow YAML を Git のツリーで確認して取り出す。同じ commit に `actions.lock` があれば加える。

`checker` に base のスクリプト、`policy` に base の設定 JSON、`candidate` に候補ファイルを置いたディレクトリを指定する。各変数に絶対パスを使う。

```sh
python3 "$checker" "$policy" "$candidate"
```

候補 commit に検査結果と入力一覧をひも付けて保存する。

- 公開ジョブのキャッシュ、公開ジョブ以外の OIDC、権限上限超過、公開ジョブで未許可の Action は `10`。
- 設定の欠落や不正、未分類の workflow・ジョブ、必須ジョブの欠落は `20`。

## Action の参照を、完全 SHA か lockfile と照合する

ロック未登録の workflow では、直接の Action 参照に完全 SHA を要求する。workflow が `actions.lock` に登録済みなら、lockfile 形式 `v0.0.3` の該当 workflow の記録を各 `uses` と照合し、固定 commit・リポジトリ ID・依存関係を確認する。 [GitHub の lockfile 仕様](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles)・[公式スキーマ](https://github.com/github/actions-lockfile/blob/main/schema/lockfile-v0.0.3.json)

- `10` はロック未登録 workflow の可変参照、登録済み workflow の記録不足や古い記録。
- `20` は読み取れないロック、未対応の形式、壊れた依存関係、ローカル Action、コンテナ参照。再利用 workflow は GitHub のロック対象外で、この例では中のジョブを検査できないため完全 SHA の参照でも `20`。

## 固定先の実在と実行時の強制を、別に確かめる

ローカル検査が確認するのは候補ファイル間の整合性まで。信頼済みの環境で公式の `gh actions-lock --verify` を使い、固定 commit が実在することと、依存先の `action.yml` が `actions.lock` と整合することを確かめる。 [公式検証の範囲](https://github.com/github/gh-actions-lock/blob/main/verify/README.md#offline-check)

実行時の強制は導入先の設定で確認し、ロックの差分をレビューする。[ビルドと配布の点検](../../assess-security-controls/SKILL.md#守りを強制する場所から引く)では、シェルや Action 内部のキャッシュ、成果物の同一性、保護ブランチと公開先の実効設定を調べる。

## zizmor は、対象漏れと候補側の抑制を防いで使う

zizmor には base commit の zizmor 設定か `--no-config` を使い、`--strict-collection` と `--no-ignores` を付ける。SARIF は検出があっても終了コードが `0` になり得るので、出力を判定する。
