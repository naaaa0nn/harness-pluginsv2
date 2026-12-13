# harness-pluginsv2

Claude Code と Codex で使うハーネスの plugin を、一つのリポジトリの marketplace から個別に導入・更新できる。

## 導入と更新

リポジトリ直下の `install-plugins.sh` は、両 marketplace にある宣言から導入する plugin と版を読む。`--local` で現在の checkout を配布元にする。GitHub を配布元にする場合は、`naaaa0nn/harness-pluginsv2` の公開と対象版の反映が前提になる。

リポジトリ内で次のコマンドを実行する。`--plugin` を省略すると全件、`--runtime` を省略すると両 runtime が対象になる。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin grill
bash "$repo/install-plugins.sh" --local --runtime codex
```

Claude Code は `CLAUDE_CONFIG_DIR`、Codex は `CODEX_HOME` を使う。未設定時はそれぞれ利用者のホームディレクトリの `.claude-personal`、`.codex-personal` を使う。導入処理は有効な版と配布元を照合する。Claude Code の対話セッションに反映するときは再起動する。

## 開発

plugin の配布物は `plugins/<plugin名>/` に置く。文章だけの plugin を加えるときは、[配布契約](.agents/rules/plugin-package-contract.md) に従って両 manifest と公開入口を置き、[Claude Code](.claude-plugin/marketplace.json) と [Codex](.agents/plugins/marketplace.json) の marketplace に登録する。

検査には Python 3.10 以上、Bash、Git、`jq`、`rg`、mikefarah 版 `yq` v4、Go 1.27 と `golangci-lint` v2.15.0 が必要である。Go の見本が使う依存を取得できる環境か、依存が揃ったキャッシュを用意する。ローカルと CI は同じ検査入口を使う。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

plugin 固有の実行時機能は [共通のテスト領域](shared/harness-tools/README.md#テストを置く場所) で検査する。成果物の判断は [評価題材](shared/validation-cases/README.md) で確かめる。

## リリースの手順

`release.py` に plugin 名と新しい版を渡す。`--apply` を付けると、その plugin の版だけを両 marketplace と両 manifest で更新する。

```bash
repo=$(git rev-parse --show-toplevel)
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version 5.3.2
python3 "$repo/shared/harness-tools/tools/release.py" --plugin grill --version 5.3.2 --apply
bash "$repo/scripts/validate.sh"
git -C "$repo" diff --check
```

対象の plugin を両 runtime に導入し、版と配布元を照合する。GitHub から導入する場合は、公開済みの版と一致する checkout から `install-plugins.sh --plugin <plugin名>` を実行する。

## 共通 agent 艦隊

このディレクトリ配下で使う艦隊定義は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/.agent-fleet に置く。`agent-fleet-plugins/scripts/fleet-runtime` へ Fleet YAML の絶対パスを渡し、起動の前に `fleet-runtime plan` で検査する。実起動（`fleet-runtime start <yaml> --execute`）は、利用者が依頼したときだけ行う。

## plugin の関係
