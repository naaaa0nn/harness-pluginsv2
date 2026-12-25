# business-core

**何が正しいかの定義そのものを確定させる入口です。** 答え合わせの相手は、業務を決める人の答え、実際に起きた一件、規則と契約です。ここが基準なので、ほかの流れはここで確定した答えを受け取ります。

一周は、目的を決める・確かめる・決める・六つの資料に書く・反例を探す、で閉じます。書く順と、その順である理由は `settle-business-core` が持ちます。書いた資料に形式モデルで反例が出たら、戻り先はこの流れの中です。

## 入口を選ぶ

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`settle-business-core`](skills/settle-business-core/SKILL.md) | 業務の目的か依頼の断片 | 一周の進行。各段で確かめたこと、確定した資料、反例、決める人へ返した問い、止まっている段 |
| [`discover`](skills/discover/SKILL.md) | 目的、実際の一件や当事者が望む場面。あれば資料・コード・運用記録 | 根拠のある事実・要求・合意・制約と、残る問い |
| [`decide`](skills/decide/SKILL.md) | 満たす結果、合意した原則、確かめた根拠、これから決めたいこと | 導いた結論と根拠、成立例と反例、原則や結果を左右する問いと推奨 |
| [`write-business-purpose`](skills/write-business-purpose/SKILL.md) | 誰のどんな困りごとか、どの定めの要求か、合意した責任の範囲 | 業務の目的。満たす結果、同時には満たせない二つのどちらを先に満たし何を譲るか、決めることと委ねること |
| [`write-business-knowledge`](skills/write-business-knowledge/SKILL.md) | 合意した定義と決まり。業務の目的が定めた満たす結果 | 業務知識。決まりと判断が切り替わる具体例 |
| [`write-business-collaboration`](skills/write-business-collaboration/SKILL.md) | 各責任の業務知識が定める判断と保証 | 業務連携。前提、引受け、義務と期限、不達のときの担い手 |
| [`write-use-case`](skills/write-use-case/SKILL.md) | 業務知識の判定規則。業務連携の引受けと期限 | ユースケース。利用者の目的と、達成・未達・回復を確かめる観測 |
| [`write-persistence`](skills/write-persistence/SKILL.md) | 確定した保存事実、確定した表、一緒に確定する範囲 | 永続化。競合や中断を含め、変更の前後で確かめられる保証 |
| [`write-query-model`](skills/write-query-model/SKILL.md) | 永続化が確定させた事実。取得の契約 | クエリ。何をどの条件・時点・順位・鮮度で返すかと、読み取り元 |
| [`verify-spec`](skills/verify-spec/SKILL.md) | 合意した決まり、仕様、具体例 | どの決まりとどの一件が食い違うか。矛盾、抜け、確かめられない約束 |
| [`verify-with-model`](skills/verify-with-model/SKILL.md) | 満たす性質、設計が許す状態と操作、前提 | 反例と、調べた範囲。Alloy・Quint の選択と、根拠を注記した形式モデル |

**一周まるごと頼むなら `settle-business-core`** です。どこから始めてどこで止めるか、反例が出たらどこへ戻るかを持ちます。人にしか決められない問いは `grill` plugin の対話で確かめます。

一つの段だけ頼むこともできます。「今後は当日中の返答が必要」という当事者の要求を確かめるのは `discover` です。当日中と翌営業日のどちらを約束するかで結果が変わるなら、`decide` で当事者に問います。確定すれば `write-*` で資料にし、`verify-spec` と `verify-with-model` で反例を探します。

資料の違いは[六つの資料の境界](internal/knowledge/SKILL.md#六つの資料の境界)、依存の向きは[資料の関係](internal/knowledge/references/document-relations.md)の図で確認できます。

## 返すものと、返さないもの

検証が返すのは、どの決まりとどの一件がどう食い違うかと、その根拠までです。**どう直すかは書かず、結果を引き受ける持ち主に返します。** 直し方を添えると、誰の結果を優先するかという合意に無い選択が、確かめた事実のように読まれるからです。[証拠が支える結論](internal/evidence-conditions/SKILL.md)

書く入口も同じで、資料の結論が変わる不足や食い違いは、結果が分かれる一件と根拠を添えて持ち主に返します。[共通の記録](internal/knowledge/references/recording.md#書く側は根拠を引き継ぐ)

ユースケース、業務連携、クエリは、この流れの外にあります。利用者が達成を確かめる観測、責任の間の引受けと期限、取得の条件と鮮度は、それぞれの持ち主が決めます。[資料が決める業務上の結果](internal/knowledge/SKILL.md#資料が決める業務上の結果)

## 資料の書式と検査

各テンプレートの固定節を残すと、検討した観点を読み手がたどれます。当てはまらない節には `該当なし。<理由>` の一行を置きます。

BDD は、資料の集まり全体で一意な `BDD-<業務領域>-<番号>` の ID、別資料を指すリンクと ID、Given・When・Then の構造を共通にします。永続化の列の表は、使う RDB の型名、NULL を許すか、取りうる値が限られる列の値をすべて示します。[BDD と採番](internal/knowledge/references/bdd-format.md)

```bash
python3 -I <package>/internal/knowledge/scripts/bdd_ids.py <資料のディレクトリ>... [--tests <テストのディレクトリ>]...
```

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin business-core
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
