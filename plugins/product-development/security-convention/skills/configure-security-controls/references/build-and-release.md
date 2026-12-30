# ビルドと配布

**外部 PR、ビルド、公開を分け、保護されたブランチが作った成果物だけを公開する。**

## 外部 PR・ビルド・公開の分離

GitHub Actions では既定を `permissions: {}` にし、ジョブは別の使い捨てランナーで動かす。外部 PR には内容を読む権限だけを渡し、書き込みトークンやシークレットを渡さない。外部のコードを権限付きの `pull_request_target` で実行しない。ビルドは保護されたブランチの承認済み commit から行う。公開ジョブは未信頼のキャッシュを使わず、同じ run の成果物 ID と digest を照合し、成果物を組み立て直さずに公開する。[GitHub Actions の安全な利用](https://docs.github.com/en/actions/reference/security/secure-use)

| ジョブ | 入力 | GitHub の権限例 |
|---|---|---|
| PR の検査 | 候補 commit。守りの判定には base のコードとポリシーを使う | `contents: read` |
| ビルド | 保護ブランチの commit と承認済み lockfile | `contents: read` |
| 公開 | ビルドの成果物 ID と digest | `id-token: write` |

Python パッケージの例では、ビルドで wheel を作り、実際に配布する版と固定済みの実行時依存から SBOM を作る。成果物 ID、ハッシュ一覧の digest、run、commit を結び付け、公開側でハッシュ一覧と実ファイルを照合する。SBOM と digest はサポート期間と照らして保持し、CI の保持期限を超えるなら削除権限を分けた保存先へ移す。公開側では候補のコードを実行せず、検証済みのファイルを指定する。

保護ブランチの ruleset は PR、コードオーナーのレビュー、必須チェック、その発行元を要求する。workflow と実行スクリプト、検査ポリシー、所有者定義、依存設定をレビュー対象にする。必須判定が対象 commit の必要な検査結果を照合し、条件でスキップしたジョブを合格に数えないようにする。公開の Environment は許すブランチやタグを絞り、承認者を置いて自己承認と管理者 bypass を止める。承認者は run・commit・digest を照合する。承認待ちと、空のランナーで依存を準備する時間を引き受ける。利用プランで必要な条件を強制できなければ、強制可能な公開経路に替える。[GitHub Environment](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)

## 公開先の資格情報

公開ジョブだけに `id-token: write` を付け、公開先は発行者、audience、リポジトリ、workflow、ref または Environment など、対応している条件を照合する。PyPI なら Trusted Publisher に GitHub の所有者・リポジトリ・workflow ファイル名・公開用 Environment を登録し、発行された `aud=pypi` のトークンを短命の資格情報に交換する。切替後は旧鍵を利用先で失効させる。短命の方式に対応しない公開先では、鍵の対象・期限・失効手段・引き受ける人を決めてから利用する。[PyPI の Trusted Publisher 設定](https://docs.pypi.org/trusted-publishers/adding-a-publisher/)

## 依存の版とインストールスクリプト

外部 Action は、審査した実行 commit に固定する。方式は [選ぶ入口](../../select-security-controls/SKILL.md#困りごとから選ぶ) の「審査した Action の版だけを実行したい」を参照する。直接固定する場合は `uses` に完全な commit SHA を指定する。ロックを使う場合は workflow と `actions.lock` を同じ変更で審査する。二次取得する実行物も、版と出所をレビューする。

依存の新規解決は、公開から **3日** を始めの待機時間にする。情報が集まる時間と更新の遅れを見て調整する。公開中の重大な弱点の修正版は、責任者が対象と版・理由・期限を記録して承認し、その版だけを待機より先に取り込める。

uv は `[tool.uv]` の `exclude-newer = "3 days"`、npm 12 は `min-release-age=3` で新規解決を制限する。CI でレビュー済み lockfile を使う。npm の待機は既存の lockfile にある版を自動で止めない。取り込む時点でも待機を求めるなら、保護された更新経路で固定版と公開時刻を照合する。[uv の exclude-newer](https://docs.astral.sh/uv/reference/settings/#exclude-newer)

npm の依存スクリプトが不要なら `npm ci --ignore-scripts` で抑止する。必要なら、対応する npm 12 で `strict-allow-scripts=true` と `package.json` の `"allowScripts": {"@example/receipt-render@1.2.3": true}` を使い、直接・間接依存の許可を取得元と版に絞る。拒否を求める構成で `--ignore-scripts` を併用すると、未承認でもインストールが成功し得る。旧版の挙動や `file:` 依存も、実際の取得経路で判定する。[npm の版別スクリプト承認](https://docs.npmjs.com/cli/v12/commands/npm-approve-scripts/)

## 出荷後に外れたとき

稼働版、SBOM、公開記録の対応を残す。後から重大な弱点が判明したときは、配布先から該当版を特定して公開を止め、修正版と固定版の差し替えを案内する。依存・公開条件・秘密の混入を繰り返し見る場合は、[検査の自動化](../../automate-security-checks/SKILL.md)に対象と期待値を渡す。CI で AI を動かす場合の権限は [AI の実行](ai-execution.md#ci-で起動する-ai)で決める。
