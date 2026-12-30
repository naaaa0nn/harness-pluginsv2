# plugin の配布契約

Claude Code と Codex は、ルートの marketplace に登録された `plugins/<分類>/<plugin名>/` を plugin ごとに導入する。配布ディレクトリには両 runtime manifest、公開入口、必要な内部 skill、参照資料、テンプレート、利用者の作業中に動くコード、ライセンスを置く。共通の保守ツール、開発資料、評価の一覧、[検証用の題材](../../shared/validation-cases/README.md)は `shared/` に置き、配布物から参照しない。

## 配布ディレクトリは、何について判断するかで二つに分けて置く

| 置き場 | 判断の対象 | 見分ける例 |
|---|---|---|
| `plugins/product-development/<plugin名>/` | 作るプロダクト。何を作るかからコードまでの、どこかを決める | 業務の決まり、設計、Go の書き方 |
| `plugins/foundations/<plugin名>/` | プロダクトに限らない。考え方と、仕事の進め方を支える | 例外を説明する捉え方、人に問うこと、文章の書き方 |

使う順番、使う頻度、ほかの plugin と組み合わせるかどうかでは分けない。どれも使い方で変わり、判断の対象は変わらないからである。

`plugins/` の直下に置けるのは、この二つと、配布しない共通の知識の `plugins/shared-knowledge/` だけである。分類の直下のディレクトリは、すべて配布ディレクトリである。plugin 名は、分類をまたいでも重ねない。`plugins/`、二つの分類、`plugins/shared-knowledge/` の直下には manifest を置かない。

## 配布物は、一つの判断が閉じる範囲で切る

**互いの答えを根拠にしないと決まらないものは、同じ配布物に入れる。一方が確定した答えを受け取るだけで、返るのが食い違いの一件だけなら、分ける。**

配布物の境界をまたぐと、資料を相対パスで指せず、一周の入口が段を直接並べられない。往復して決まる判断を境界で割ると、同じ判断が両側に複製され、戻り先が途切れる。

| | 例 | 理由 |
|---|---|---|
| 同じ配布物に入れる | 機能ごとの目標の値と作り方、部品の分割、クラウドの構成と費用 | 目標の値は費用との釣り合いで決まり、費用は分割を置かないと出ない。満たせないか予算を超えれば、目標の値か分割へ戻る |
| 分ける | 業務の決まりと、技術設計 | 技術設計は業務の約束と決まりを受け取る。返すのは「どう分けても守れない」という一件だけで、約束を決め直さない |
| 破る例：割りすぎ | クラウドの構成と費用だけを、別の配布物に出す | 「満たせない」「予算超過」という答えが配布物をまたいで戻り、根拠と未決の扱いが両側に複製される |
| 破る例：まとめすぎ | 何が正しいかの決まりを、技術設計に入れる | 業務の決まりを、構造の都合で変えられるようになる |

出力が誤っていたとき何に照らせば分かるかは、配布物を切る基準にしない。一つの機能の作り方と全体の構成のように、照らす相手が違っても互いの答えが要るものがあるからである。照らす相手は、[入口を分けるとき](../../shared/docs/ハーネスプラグインの設計原則.md#独立に壊れるものは入口を分け互いの答えが要るものは同じ配布物に置く)と、[解きたい問いから入口を引く地図](../../shared/docs/要件から実装と検証までの全体像.md#解きたい問いから資料と入口を選ぶ)に使う。

工程、作業の種類、道具、題材の違いは、分ける理由にしない。名前は、その配布物が閉じる判断の対象を、利用者が仕事で口にする言葉で付ける。

## marketplace と manifest の宣言をそろえる

[Claude Code の marketplace](../../.claude-plugin/marketplace.json) は `plugins[].source` に `./plugins/<分類>/<plugin名>` を置く。[Codex の marketplace](../plugins/marketplace.json) は同じパスを `{source: local, path: "./plugins/<分類>/<plugin名>"}` で宣言する。両 marketplace と実際の配布ディレクトリの集合を一致させ、名前と配布元を一度ずつ登録する。

配布ディレクトリ直下の `.claude-plugin/plugin.json` と `.codex-plugin/plugin.json` は、同じ名前・version・公開入口・`metadata.harness` を持つ。名前と version は marketplace の項目に合わせる。`metadata.harness.marketplace` は marketplace の名前に合わせる。画面での表示名や capability を書く `interface` は Codex だけが読むので、Codex の manifest にだけ置く。

## runtime に見せる入口を宣言する

両 manifest の `skills` は `./skills/<入口名>` の一覧で、公開入口のディレクトリと過不足なく一致する。Codex の capability は公開入口があるときに `Skills` を含める。ルートの `Scripts` capability や `Hooks` capability を宣言した場合は、対応する配布物も置く。

内部 skill と公開入口は、それぞれの `SKILL.md` にディレクトリ名と同じ `name` と、入口の役割を示す `description` を持つ。内部部品は `metadata.harness.internalPlugins` に名前とパスを宣言する。hook を担う内部部品は、両 manifest と実在する hook 定義を持ち、runtime が hook の宣言に従って呼ぶ。配布物の symlink は使わない。

## 知識は使う skill に合わせて置く

**Claude Code と Codex が依頼に応じて選ぶのは公開 skill なので、本文からたどれない知識は、作業者が必要なときに見つけられない。** [Claude Code の skill の説明](https://code.claude.com/docs/en/skills)、[Codex の skill の説明](https://learn.chatgpt.com/docs/build-skills)

| 置き場 | 置くもの |
|---|---|
| `skills/<名前>/SKILL.md` | 利用者が単独で頼めて、そのまま使える成果を返す仕事 |
| `skills/<名前>/references/` | 一つの skill が、必要な場面で読む資料 |
| `internal/<名前>/` | 単独では頼まれず、同じ plugin の二つ以上の公開 skill が直接呼ぶ部品。別の内部部品が使う部品や、複数の plugin が使う知識のコピーもここに置く |
| `plugins/shared-knowledge/` | 二つ以上の plugin が使う知識。コピーした先で使う公開 skill が一つでも `internal/` に置く |

**`internal/` の資料は、一つのテーマにつき一つにする。** テーマとは、答える問いである。答えが別々に変わるものや、名前から分からない判断が混ざっていれば分ける。混ざると、要る skill から参照されなくなる。

**`SKILL.md` は80行を目安にする。** 公開 skill にも `internal/` にも当てはめる。超えたら、テーマが混ざっていないか、特定の場面だけで使う説明が本文に無いかを確かめて分ける。目安なので、超えただけでは不合格にしない。条件や理由を削って収めない。

**人に背景や良さを説明する文章は、plugin 直下の `README.md` と `コンセプト.md` に置く。** `SKILL.md` と `internal/` には、エージェントの判断を変えることだけを書く。二つの文書も配布物に同梱する。導入した人が読めるようにするためで、skill の本文から指さないので、エージェントが読む量は増えない。

見直しは [`review-internal-knowledge`](../skills/review-internal-knowledge/SKILL.md) の手順で行う。

**単独で頼まれる判断は、その公開 skill の本文と `references/` が持つ。** 別の skill でその判断が必要になったら、使う段で判断を持つ公開 skill の `SKILL.md` を指す。その `references/` は、判断を持つ skill から読む。判断のすべてを `internal/` に置くと、依頼を受ける入口から判断の内容まで一段遠くなる。

直接の使い手が公開 skill 一つだけになった部品は、その skill の `references/` へ移動する。二つ目の skill が同じ資料を直接使い始めたら `internal/` へ移動する。使い手がなくなった資料は削除する。複数の plugin が使う知識は、使う plugin の数で置き場を決める。

- **守る例**　請求額を確定する skill と請求書を訂正する skill が、税額の端数を処理する段で同じ `internal/` の資料を指す。訂正理由の記入例は、訂正する skill の `references/` に置く。
- **破る例**　訂正する skill だけが使う記入例を `internal/` に置き、plugin の README だけから指す。訂正を頼まれた作業者は、skill の本文から記入例を見つけられない。

公開 skill の本文から同じ plugin 内のリンクをたどり、読む資料（Markdown）に届くかを検査する。コマンドで実行するコードや `import` で使うコードは、実行や読み込みで使われるため、配置検査の対象から外す。部品内の Markdown を本文から直接指すか、本文から自分の `references/` だけをたどって指す公開 skill を数える。資料を読む場面と、その資料で決めることは[指示内容のレビュー](deterministic-validation.md)で確かめる。

内部部品 A が内部部品 B を直接指し、A に B を通らずに公開 skill から届くなら、B は `internal/` に残す。公開 skill の `references/` に移動すると A から指せなくなるためである。A を使う公開 skill は、B の使い手に数えない。

## 複数の plugin が使う知識は、一か所に置いてコピーする

**同じ答えを出すべき知識は、`plugins/shared-knowledge/<話題>/` に一つだけ置く。** 二か所に書くと、片方だけが直って食い違う。同じ知識とは、片方を変えたら、もう片方も必ず変えるものをいう。言葉が似ていても、別々に変わるなら共通にしない。

どの plugin がどの話題を使うかは、`plugins/shared-knowledge/distribution.json` に書く。[コピーする道具](../../shared/harness-tools/tools/sync-shared-knowledge.py)が、使う plugin の `internal/<話題>/` へコピーし、両 manifest の `internalPlugins` に名前を足す。

```bash
repo=$(git rev-parse --show-toplevel)
python3 "$repo/shared/harness-tools/tools/sync-shared-knowledge.py" "$repo"
```

- **一つのファイルは、一つの問いに答える。** 別々の理由で変わるものは、別のファイルにする。使う plugin が一つだけの知識は、共通に置かず、その plugin が持つ。
- **話題 A から話題 B を指せるのは、A を使う plugin がすべて B も使うときだけである。** plugin が持つ資料は指さない。破ると、コピーした先でリンクが切れ、リンクの検査が落ちる。
- **人が直すのは `plugins/shared-knowledge/` だけである。** コピーだけを直すと、[検査入口](../../scripts/validate.sh)が不一致で落ちる。
- **コピーも commit する。** plugin は一つだけでも導入され、runtime は配布元の commit から、その plugin のディレクトリだけを取る。共通の置き場を指す symlink は、Codex が導入のときに落とす。
- **知識を直したら、それを使うすべての plugin の version を上げる。**
- **特定の plugin の事情、その入口の名前、見本の題材を書かない。** どの plugin に入っても、そのまま読めるようにする。

## 配布元を離れても資料と実行先に届くようにする

仕事で使うファイルと、同梱された見本間の参照は、同じ配布範囲に置く。公開入口は、同じ package の内部 skill にある `examples/` と `references/` を直接指せる。

共通の見本が互いを引用し合う場合は、まとめて内部部品に置く。入口ごとに分けると、見本間の引用が切れるからである。

各 plugin は、自分の入出力、書式、保証を定め、必要な資料を同じ package に置く。成果の受け渡しと書式や規約の調整は、組み合わせる利用側が担う。

## 流れを一周させる入口は、段の順と戻り先を持つ

一つの流れを一周させる入口（playbook）は、**次の段へ進める条件、止まって持ち主に返す条件、反例が出たときの戻り先**を持つ。

## 本文ではほかの plugin を指さず、関係は README に書く

**配布物の本文、テンプレート、検査の文言は、ほかの plugin とその入口を、名前でも指さない。** 一つだけを導入した人が、最後まで仕事を終えられるようにするためである。名前で指すと、その plugin が無い人は手順の途中で止まり、相手が入口の名前や成果の形を変えると、指した側の手順が誤りになる。

- 確かめ方が要るなら、その場で要る条件を書く。相手の中身を転記しない。
- 判断を渡すか戻すなら、「業務の決まりを決める人」のように、相手の役割と渡すものを書く。

組み合わせると何が良くなるかは、配布物の直下の `README.md` の「ほかの plugin と組み合わせる」に、受け取るもの、渡すもの、無いときの進め方として書く。両側の README を一緒に直し、同じ受け渡しを書く。入口は導入する人が選ぶので、README は名前で指してよい。

配布契約の形式と配布処理の動作は、リポジトリ直下の [検査入口](../../scripts/validate.sh) が確かめる。指示や作業成果の確認は [検証の規約](deterministic-validation.md) に従う。
