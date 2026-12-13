# harness-pluginsv2

Claude Code と Codex の両方で使う harness plugins の source 群である。各サブディレクトリが独立した git repository で、GitHub の `nakamori-naoya/<repo>` を marketplace として公開している。エージェントへの共通の指示は [/Users/naoya-nakamori/Documents/Github/harness-pluginsv2/AGENTS.md](/Users/naoya-nakamori/Documents/Github/harness-pluginsv2/AGENTS.md) にある。

入口の選び方と成果物の照合は、[ハーネスプラグインの設計原則](docs/ハーネスプラグインの設計原則.md)にまとめた。

要件から業務知識、ドメインモデル、データモデル、設計、テスト、Go・React の実装へ渡す判断の関係は[要件から実装と検証までの全体像](docs/要件から実装と検証までの全体像.md)にまとめた。

## 導入と更新

plugin は必ず GitHub の marketplace 経由で導入する。ローカル checkout を marketplace として登録すると、CI で検証した配布物と違うものが動くからである。

```bash
bash /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/install-plugins.sh                 # Claude Code と Codex の両方
bash /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/install-plugins.sh --runtime claude
bash /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/install-plugins.sh --runtime codex
```

導入先は personal 設定である。Claude Code は `CLAUDE_CONFIG_DIR`（未設定なら `~/.claude-personal`）、Codex は `CODEX_HOME`（未設定なら `~/.codex-personal`）を使う。何度実行しても同じ結果になる。Claude Code の対話セッションへ反映するには再起動が要る。導入する marketplace の一覧は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/harness-tools/tools/install-plugins.sh の `MARKETPLACES` にある。

## リリースの手順

version を上げるときは、`python3 ../harness-tools/tools/release.py --repo <repository の絶対パス> --plugin <名前> --version <semver> --apply` で両 marketplace と両 manifest の version を同時に更新する。release の記録ファイルは作らず、変更の要点は commit と PR に書く。PR を main へマージしたら、その repository の local の main を fast-forward し、上の導入コマンドを実行する。

導入の後は、両 runtime の plugin 一覧で、対象 plugin の version と source がマージした main と一致することを確かめる。片方の runtime で導入か照合が失敗したら、完了とせず、失敗した runtime と plugin を報告する。同じ version の中身を入れ直すときも、cache を直接編集せず、marketplace の更新と plugin の再導入で行う。新しい plugin repository を足すときは、マージの前に `MARKETPLACES` へ登録する。

## 開発

各 repository の変更は、その repository で `bash scripts/validate.sh` を、この workspace で `bash /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/scripts/validate.sh <repository の絶対パス>` を実行して検証する。保守用の tool（root の検査、release、install と CI の共通 step）の実装は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/harness-tools にだけあり、各 repository は `../harness-tools/tools/` を呼ぶ。

## 共通 agent 艦隊

このディレクトリ配下で使う艦隊定義は /Users/naoya-nakamoriq/Documents/Github/harness-pluginsv2/.agent-fleet に置く。`agent-fleet-plugins/scripts/fleet-runtime` へ Fleet YAML の絶対パスを渡し、起動の前に `fleet-runtime plan` で検査する。実起動（`fleet-runtime start <yaml> --execute`）は、利用者が依頼したときだけ行う。
