# plugin の配布契約

Claude Code と Codex は、ルートの marketplace に登録された `plugins/<plugin名>/` を plugin ごとに導入する。配布ディレクトリには両 runtime manifest、公開入口、必要な内部 skill、参照資料、テンプレート、利用者の作業中に動くコード、ライセンスを置く。共通の保守ツール、開発資料、評価の一覧は `shared/` に置く。

## `plugins/` の直下に配布ディレクトリを置く

配布ディレクトリの置き場は plugin 名だけで決まる。`plugins/` 直下のディレクトリはすべて配布ディレクトリであり、`plugins/` には manifest を置かない。

## marketplace と manifest の宣言を揃える

[Claude Code の marketplace](../../.claude-plugin/marketplace.json) は `plugins[].source` に `./plugins/<plugin名>` を置く。[Codex の marketplace](../plugins/marketplace.json) は同じパスを `{source: local, path: "./plugins/<plugin名>"}` で宣言する。両 marketplace と実際の配布ディレクトリの集合を一致させ、名前と配布元を一度ずつ登録する。

配布ディレクトリ直下の `.claude-plugin/plugin.json` と `.codex-plugin/plugin.json` は、同じ名前・version・公開入口・`metadata.harness` を持つ。名前と version は marketplace の項目に合わせる。`metadata.harness.marketplace` は marketplace の名前に合わせる。

## runtime に見せる入口を宣言する

両 manifest の `skills` は `./skills/<入口名>` の一覧で、公開入口のディレクトリと過不足なく一致する。Codex の capability は公開入口があるときに `Skills` を含める。ルートの `Scripts` capability や `Hooks` capability を宣言した場合は、対応する配布物も置く。

同じ判断を複数の入口で使う場合は `internal/<名前>/` に置き、`metadata.harness.internalPlugins` に名前とパスを宣言する。内部 skill と公開入口は、それぞれの `SKILL.md` にディレクトリ名と同じ `name` と、入口の役割を示す `description` を持つ。hook を担う内部部品は、両 manifest と実在する hook 定義を持つ。配布物の symlink は使わない。

## 流れをまたぐ判断は、持ち主を一つ置いて複製する

複数の流れが同じ判断を使うことがある。配布物は導入先で version ごとのディレクトリに置かれるため、ほかの配布物を相対パスで指すと相手の version を焼き付けることになり、相手が version を上げても古い version を読み続ける。壊れずに古くなるので、参照では解けない。

持ち主を `shared/common/<名前>/` に一つ置き、使う配布物が `metadata.harness.sharedInternal` に名前を並べる。名前は `internalPlugins` にも持ち、`internal/<名前>/` へ複製してリポジトリに commit する。runtime は配布元の commit からディレクトリをそのまま取るため、導入時の生成では間に合わない。

複製は `shared/harness-tools/tools/sync-common.py` が作る。人が直すのは持ち主だけで、複製側を直すと [検査入口](../../scripts/validate.sh) が持ち主との不一致で落ちる。持ち主を直したら、複製を持つすべての配布物の version を上げる。

内部 skill の `examples/` と `references/` は、同じ package の公開入口から直接指してよい。作例が互いを引用し合う場合は、作例の集まりごと内部 skill に置く。入口ごとに分けると、分割したときに引用が切れるからである。

## 配布元を離れても資料と実行先に届くようにする

仕事で使うファイルは skill 自身のディレクトリか、同じ package の共有領域から読めるようにする。公開入口から同じ package の内部判断を使う場合は、内部入口へのローカルリンクを明示する。同梱された見本間の参照も同じ配布範囲に置く。

各 plugin は、自分の入出力、書式、保証を定め、必要な資料を同じ package に置く。他の plugin の資料を相対パスで指さない。成果の受け渡しと書式や約束の調整は、組み合わせる利用側が担う。

## 流れを一周させる入口は、段の順と戻り先を持つ

一つの流れを一周させる入口（playbook）は、同じ package の公開入口を段の順に並べてよい。指せるのは入口の `SKILL.md` までで、入口の中身は指さない。段を並べるだけでは出力が変わらないので、**次の段へ進める条件、止まって持ち主に返す条件、反例が出たときの戻り先**を持つ。

ほかの plugin の入口は、相対パスではなく名前で指す。`<plugin 名> plugin の <入口名>` と書けば、その plugin が導入されていなくても読んだ人が何をすべきか分かり、導入されていれば runtime が名前で解決する。version を焼き付けないので、相手が version を上げても古い判断を読まない。

配布契約の形式と配布処理の動作は、リポジトリ直下の [検査入口](../../scripts/validate.sh) が確かめる。指示や作業成果の確認は [検証の規約](deterministic-validation.md) に従う。
