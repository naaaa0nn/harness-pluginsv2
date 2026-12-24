# bdd-discovery-and-formulation

**今ある答えを確かめるなら `discover`、少数の原則で一貫した答えを決めるなら `decide`、確定した答えを資料と具体例にするなら `write-*` を使います。** 一つの対話で事実の確認と決定を行き来できます。答えと根拠が揃っている論点は、必要な資料を書く入口に直接渡せます。

## 知りたいことや作りたい資料から入口を選ぶ

「今後は当日中の返答が必要」という当事者の要求を確かめるのは `discover` です。所管のルールで引受け手が一意に決まるなら、その場で導けます。当日中と翌営業日のどちらを約束するかで結果が変わるなら、`decide` で当事者に問います。期限と引受け手が確定すれば `write-business-collaboration` で資料にできます。資料の違いは[五つの資料の境界](internal/knowledge/SKILL.md#五つの資料の境界)、業務知識を中核にした資料どうしの依存の向きは[資料の関係](internal/knowledge/references/document-relations.md)の図で確認できます。

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`discover`](skills/discover/SKILL.md) | 目的、実際の一件や当事者が望む場面。あれば資料・コード・運用記録 | 根拠のある事実・要求・合意・制約と、残る問い |
| [`decide`](skills/decide/SKILL.md) | 守る結果、合意した原則、確かめた根拠、これから決めたいこと | 導いた結論と根拠、成立例と反例、原則や結果を左右する問いと推奨 |
| [`write-business-knowledge`](skills/write-business-knowledge/SKILL.md) | 合意した業務の目的・責任・定義・決まり | 業務知識。決まりと判断が切り替わる具体例。値の置き換えだけで済む業務は、値が誰のどの判断を変えるかを中心にした短い資料になる |
| [`write-business-collaboration`](skills/write-business-collaboration/SKILL.md) | 責任の間で合意した前提・義務・期限 | 業務連携。誰が何を引き受け、相手が何を期待できるか |
| [`write-use-case`](skills/write-use-case/SKILL.md) | 合意した目的、働きかけ、観測できる結果 | ユースケース。達成・未達・回復を確認できる場面 |
| [`write-persistence`](skills/write-persistence/SKILL.md) | 確定した保存事実、論理表、一緒に確定する範囲 | 永続化。競合や中断を含め、変更の前後で確かめられる保証 |
| [`write-query-model`](skills/write-query-model/SKILL.md) | 確定した取得仕様。あれば読み取り元 | クエリ。具体的な取得結果と、その結果を根拠から導ける範囲 |

## 判断の持ち主と対象範囲

一意に導ける答えと、新しい約束について誰が判断するかは[共通の判断原則](internal/knowledge/SKILL.md)に従います。書く入口は、資料の結論が変わる不足や食い違いを、結果が分かれる一件と根拠を添えて原因に応じた持ち主に返します。[共通の記録](internal/knowledge/references/recording.md#書く側は根拠を引き継ぐ)

資料の決まりと合わない一件が見つかったら、決まりの識別子と、どう食い違うかの一文を、その資料を書く入口に渡します。決まりを直すか、どう直すか、持ち主に問うかは[食い違いの扱い](internal/knowledge/references/recording.md#食い違いを受けて決まりを直すか決める)で決めます。

五つの資料は、業務上の期待結果とその確かめ方を扱います。公開操作の入出力、本人確認の方法と守る損失、品質水準と規模、既存データの移行手順、人とソフトウェアの分担、画面表示、実装や物理設計は、それぞれの設計を担う側が決めます。[資料が決める業務上の結果](internal/knowledge/SKILL.md#資料が決める業務上の結果)

## 資料の書式と検査

各テンプレートの固定節を残すと、検討した観点を読み手がたどれます。当てはまらない節には `該当なし。<理由>` の一行を置きます。業務知識は、判断の根拠と扱う場面に漏れがないかを本文と具体例から確かめます。業務知識と永続化のどちらが順や重なりを扱うかは、[五つの資料の境界](internal/knowledge/SKILL.md#五つの資料の境界)に従います。

BDD は、資料の集まり全体で一意な `BDD-<業務領域>-<番号>` の ID、別資料を指すリンクと ID、Given・When・Then の構造（Given と Then の後に And で一行に一つずつ事実を続け、When は一つの出来事だけにする）を共通にします。永続化・クエリのデータ表は後続処理が読み取れる書式で示します。永続化の列の表は、使う RDB の型名（PostgreSQL なら `uuid`、`text` など）、NULL を許すか、取りうる値が限られる列の値をすべて示します。永続化の検査は、分類表の見出しに `系列` がある書式を拒み、列の型・NULL・取りうる値と、BDD の値がそれらに合うかを照合します。Mermaid の ER 図を置いた資料では、列・NULL・関係が論理表と一致するかも照合します。[BDD と採番](internal/knowledge/references/bdd-format.md)

### ID の重複とテストの名乗りを一覧にする

業務領域の語は、業務領域のディレクトリの `README.md` に `` 業務領域ID: `SHOP` `` の一行で宣言します。番号は業務領域ごとの連番です。次のコマンドは、渡した資料のディレクトリの下の ID を業務領域ごとにまとめて最大の番号と重複を出し、`--tests` に渡したテストが名乗っていない ID、資料に無い ID の名乗りも一覧にします。一覧を出すだけなので、漏れがあっても終了コードは 0 です。

```bash
python3 -I <package>/internal/knowledge/scripts/bdd_ids.py <資料のディレクトリ>... [--tests <テストのディレクトリ>]...
```

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin bdd-discovery-and-formulation
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
