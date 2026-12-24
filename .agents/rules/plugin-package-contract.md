# plugin の配布契約

Claude Code と Codex は、ルートの marketplace に登録された `plugins/<分類>/<plugin名>/` を plugin ごとに導入する。配布ディレクトリには両 runtime manifest、公開入口、必要な内部 skill、参照資料、テンプレート、利用者の作業中に動くコード、ライセンスを置く。共通の保守ツール、開発資料、評価の一覧は `shared/` に置く。

## 答え合わせの相手で分類し、その直下に配布ディレクトリを置く

`plugins/` 直下の分類名は [配布契約の分類一覧](plugin-categories.json) で定める。**分類は、その plugin の出力が誤っていたとき、何に照らせば分かるかで切る。** 工程、作業の種類、使う道具、技術では切らない。これらは、同じものを守る入口を別の分類へ割り、どの流れに入口が無いかを見えなくする。

分類は配布にも参照にも版にも効かない。`plugin.json` に分類名は現れず、runtime も入口を選ぶ側も読まない。効くのは保守する側の地図としてだけなので、**新しい plugin の置き場が一意に決まること**と、**plugin が一つも無い分類が、その流れに入口が無いことを示すこと**の二つだけを求める。

配布ディレクトリは分類の直下に置き、分類のディレクトリには manifest を置かない。

## marketplace と manifest の宣言を揃える

[Claude Code の marketplace](../../.claude-plugin/marketplace.json) は `plugins[].source` に `./plugins/<分類>/<plugin名>` を置く。[Codex の marketplace](../plugins/marketplace.json) は同じパスを `{source: local, path: "./plugins/<分類>/<plugin名>"}` で宣言する。両 marketplace と実際の配布ディレクトリの集合を一致させ、名前と配布元を一度ずつ登録する。

配布ディレクトリ直下の `.claude-plugin/plugin.json` と `.codex-plugin/plugin.json` は、同じ名前・版・公開入口・`metadata.harness` を持つ。名前と版は marketplace の項目に合わせる。`metadata.harness.marketplace` は marketplace の名前に合わせる。

## runtime に見せる入口を宣言する

両 manifest の `skills` は `./skills/<入口名>` の一覧で、公開入口のディレクトリと過不足なく一致する。Codex の capability は公開入口があるときに `Skills` を含める。ルートの `Scripts` capability や `Hooks` capability を宣言した場合は、対応する配布物も置く。

同じ判断を複数の入口で使う場合は `internal/<名前>/` に置き、`metadata.harness.internalPlugins` に名前とパスを宣言する。内部 skill と公開入口は、それぞれの `SKILL.md` にディレクトリ名と同じ `name` と、入口の役割を示す `description` を持つ。hook を担う内部部品は、両 manifest と実在する hook 定義を持つ。配布物の symlink は使わない。

## 配布元を離れても資料と実行先に届くようにする

仕事で使うファイルは skill 自身のディレクトリか、同じ package の共有領域から読めるようにする。公開入口から同じ package の内部判断を使う場合は、内部入口へのローカルリンクを明示する。同梱された見本間の参照も同じ配布範囲に置く。

各 plugin は、自分の入出力、書式、保証を定め、必要な資料を同じ package に置く。他の plugin の名前や資料を使った誘導・参照は、利用側の案内に置く。成果の受け渡しと書式や約束の調整は、組み合わせる利用側が担う。

配布契約の形式と配布処理の動作は、リポジトリ直下の [検査入口](../../scripts/validate.sh) が確かめる。指示や作業成果の確認は [検証の規約](deterministic-validation.md) に従う。
