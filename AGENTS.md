# harness-pluginsv2

このディレクトリは、Claude Code と Codex の両方で使う plugin の repository を束ねる workspace である。各サブディレクトリが独立した git repository で、このディレクトリ自体は git repository ではない。ここに置くのは、全 repository に共通する指示だけである。各 repository の AGENTS.md は、この文書を指す一行と、その repository だけの規則を持つ。

## 作業の前に読むもの

次の四つを読み、すべての変更と評価に当てはめる。

- /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/.agents/rules/harness-principles.md は、判断の原則である。
- /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/.agents/rules/deterministic-validation.md は、検査スクリプトに判定させてよいことの境界である。
- /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/.agents/rules/plugin-package-contract.md は、plugin package の配置と、ほかの plugin への頼り方である。
- /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/.agents/rules/evaluation-cases.md は、評価に使う五つの題材、入力と完成資料の扱い、採点の境界を定める。

skill を作るときに固有の判断は、skill-authoring の `author-skill` が持つ。

安全と事前許可は、利用者全体の指示 /Users/naoya-nakamoriq/.config/ai-instructions/global.md に従う。ここでは書き直さない。

## 完了判定とリリース

plugin の repository の変更は、その repository で `git diff --check` と `bash scripts/validate.sh` が通ったときに完了とする。あわせて、この workspace で `bash /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/scripts/validate.sh <repository の絶対パス>` を実行する。検査の共通の部分は /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/harness-tools にだけ置き、各 repository は複製を持たない。

version を上げて main へマージしたら、/Users/naoya-nakamori/Documents/Github/harness-pluginsv2/install-plugins.sh で両 runtime へ導入し、導入された version と中身がマージした main と一致するのを確かめるまでを一つの作業とする。手順は /Users/naoya-nakamori/Documents/Github/harness-pluginsv2/README.md にある。
