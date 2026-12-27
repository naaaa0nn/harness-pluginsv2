# plugin の配布契約

Claude Code と Codex は、ルートの marketplace に登録された `plugins/<plugin名>/` を plugin ごとに導入する。配布ディレクトリには両 runtime manifest、公開入口、必要な内部 skill、参照資料、テンプレート、利用者の作業中に動くコード、ライセンスを置く。共通の保守ツール、開発資料、評価の一覧は `shared/` に置く。

## `plugins/` の直下に配布ディレクトリを置く

配布ディレクトリの置き場は plugin 名だけで決まる。`plugins/` 直下のディレクトリは、共通の知識を置く `plugins/shared-knowledge/` を除いて、すべて配布ディレクトリである。`plugins/` と `plugins/shared-knowledge/` には manifest を置かない。

## 配布物は、一つの判断が閉じる範囲で切る

**互いの答えを根拠にしないと決まらないものは、同じ配布物に入れる。一方が確定した答えを受け取るだけで、返るのが食い違いの一件だけなら、分ける。**

配布物の境界をまたぐと、資料を相対パスで指せず、一周の入口が段を直接並べられない。往復して決まる判断を境界で割ると、同じ判断が両側に複製され、戻り先が途切れる。

| | 例 | 理由 |
|---|---|---|
| 同じ配布物に入れる | 非機能要件、コンポーネント分割と連携方式、クラウドの構成と費用 | 非機能要件は費用との釣り合いで決まり、費用は分割を置かないと出ない。満たせないか予算を超えれば、非機能要件か分割へ戻る |
| 分ける | 業務の決まりと、技術設計 | 技術設計は業務の目的を受け取る。返すのは「どう分けても守れない」という一件だけで、目的を決め直さない |
| 破る例：割りすぎ | クラウドの構成と費用だけを、別の配布物に出す | 「満たせない」「予算超過」という答えが配布物をまたいで戻り、根拠と未決の扱いが両側に複製される |
| 破る例：まとめすぎ | 何が正しいかの決まりを、技術設計に入れる | 業務の決まりを、構造の都合で変えられるようになる |

出力が誤っていたとき何に照らせば分かるかは、配布物を切る基準にしない。非機能要件とコンポーネント分割のように、照らす相手が違っても互いの答えが要るものがあるからである。照らす相手は、[入口を分けるとき](../../shared/docs/ハーネスプラグインの設計原則.md#独立に壊れるものは入口を分け互いの答えが要るものは同じ配布物に置く)と、[解きたい問いから入口を引く地図](../../shared/docs/要件から実装と検証までの全体像.md#解きたい問いから資料と入口を選ぶ)に使う。

工程、作業の種類、道具、題材の違いは、分ける理由にしない。名前は、その配布物が閉じる判断の対象を、利用者が仕事で口にする言葉で付ける。

## marketplace と manifest の宣言をそろえる

[Claude Code の marketplace](../../.claude-plugin/marketplace.json) は `plugins[].source` に `./plugins/<plugin名>` を置く。[Codex の marketplace](../plugins/marketplace.json) は同じパスを `{source: local, path: "./plugins/<plugin名>"}` で宣言する。両 marketplace と実際の配布ディレクトリの集合を一致させ、名前と配布元を一度ずつ登録する。

配布ディレクトリ直下の `.claude-plugin/plugin.json` と `.codex-plugin/plugin.json` は、同じ名前・version・公開入口・`metadata.harness` を持つ。名前と version は marketplace の項目に合わせる。`metadata.harness.marketplace` は marketplace の名前に合わせる。

## runtime に見せる入口を宣言する

両 manifest の `skills` は `./skills/<入口名>` の一覧で、公開入口のディレクトリと過不足なく一致する。Codex の capability は公開入口があるときに `Skills` を含める。ルートの `Scripts` capability や `Hooks` capability を宣言した場合は、対応する配布物も置く。

同じ判断を複数の入口で使う場合は `internal/<名前>/` に置き、`metadata.harness.internalPlugins` に名前とパスを宣言する。内部 skill と公開入口は、それぞれの `SKILL.md` にディレクトリ名と同じ `name` と、入口の役割を示す `description` を持つ。hook を担う内部部品は、両 manifest と実在する hook 定義を持つ。配布物の symlink は使わない。

## 複数の plugin が使う知識は、一か所に置いて写す

**同じ答えを出すべき知識は、`plugins/shared-knowledge/<話題>/` に一つだけ置く。** 二か所に書くと、片方だけが直って食い違う。同じ知識とは、片方を変えたら、もう片方も必ず変えるものをいう。言葉が似ていても、別々に変わるなら共通にしない。

どの plugin がどの話題を使うかは、`plugins/shared-knowledge/distribution.json` に書く。[写す道具](../../shared/harness-tools/tools/sync-shared-knowledge.py)が、使う plugin の `internal/<話題>/` へ写し、両 manifest の `internalPlugins` に名前を足す。

```bash
repo=$(git rev-parse --show-toplevel)
python3 "$repo/shared/harness-tools/tools/sync-shared-knowledge.py" "$repo"
```

- **人が直すのは `plugins/shared-knowledge/` だけである。** 写しだけを直すと、[検査入口](../../scripts/validate.sh)が不一致で落ちる。
- **写しも commit する。** plugin は一つだけでも導入され、runtime は配布元の commit から、その plugin のディレクトリだけを取る。共通の置き場を指す symlink は、Codex が導入のときに落とす。
- **知識を直したら、それを使うすべての plugin の version を上げる。**
- **特定の plugin の事情、その入口の名前、見本の題材を書かない。** どの plugin に入っても、そのまま読めるようにする。

内部 skill の `examples/` と `references/` は、同じ package の公開入口から直接指してよい。作例が互いを引用し合う場合は、作例の集まりごと内部 skill に置く。入口ごとに分けると、分割したときに引用が切れるからである。

## 配布元を離れても資料と実行先に届くようにする

仕事で使うファイルは skill 自身のディレクトリか、同じ package の共有領域から読めるようにする。公開入口から同じ package の内部判断を使う場合は、内部入口へのローカルリンクを明示する。同梱された見本間の参照も同じ配布範囲に置く。

各 plugin は、自分の入出力、書式、保証を定め、必要な資料を同じ package に置く。成果の受け渡しと書式や規約の調整は、組み合わせる利用側が担う。

## 流れを一周させる入口は、段の順と戻り先を持つ

一つの流れを一周させる入口（playbook）は、同じ package の公開入口を段の順に並べてよい。指せるのは入口の `SKILL.md` までで、入口の中身は指さない。段を並べるだけでは出力が変わらないので、**次の段へ進める条件、止まって持ち主に返す条件、反例が出たときの戻り先**を持つ。

## 本文ではほかの plugin を指さず、関係は README に書く

**配布物の本文、テンプレート、検査の文言は、ほかの plugin とその入口を、名前でも指さない。** 一つだけを導入した人が、最後まで仕事を終えられるようにするためである。名前で指すと、その plugin が無い人は手順の途中で止まり、相手が入口の名前や成果の形を変えると、指した側の手順が誤りになる。

- 確かめ方が要るなら、その場で要る条件を書く。相手の中身を写さない。
- 判断を渡すか戻すなら、「業務の決まりを決める人」のように、相手の役割と渡すものを書く。

組み合わせると何が良くなるかは、配布物の直下の `README.md` の「ほかの plugin と組み合わせる」に、受け取るもの、渡すもの、無いときの進め方として書く。両側の README を一緒に直し、同じ受け渡しを書く。入口は導入する人が選ぶので、README は名前で指してよい。

配布契約の形式と配布処理の動作は、リポジトリ直下の [検査入口](../../scripts/validate.sh) が確かめる。指示や作業成果の確認は [検証の規約](deterministic-validation.md) に従う。
