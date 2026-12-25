# bdd-discovery-and-formulation

**利用者が達成を確かめる観測、責任の間の引受けと期限、取得の条件と鮮度を、資料と BDD にします。** 何が正しいかの定義そのものは `business-core` plugin が持ち、ここはその答えを受け取ります。

## 入口を選ぶ

期限と引受け手が確定していれば `write-business-collaboration` で資料にできます。確定していなければ、`business-core` の `discover` と `decide` で当事者に確かめてから戻ります。資料の違いは[五つの資料の境界](internal/knowledge/SKILL.md#五つの資料の境界)、業務知識を中核にした資料どうしの依存の向きは[資料の関係](internal/knowledge/references/document-relations.md)の図で確認できます。

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`write-business-collaboration`](skills/write-business-collaboration/SKILL.md) | 責任の間で合意した前提・義務・期限 | 業務連携。誰が何を引き受け、相手が何をいつまで期待できるか。不達と無応答のとき誰が続けるか |
| [`write-use-case`](skills/write-use-case/SKILL.md) | 合意した目的、働きかけ、観測できる結果 | ユースケース。達成・未達・回復を確認できる場面 |
| [`write-query-model`](skills/write-query-model/SKILL.md) | 確定した取得仕様。あれば読み取り元 | クエリ。取得結果と、条件・時点・順位・鮮度を満たす根拠 |

## 判断の持ち主と対象範囲

一意に導ける答えと、新しい約束について誰が判断するかは[共通の判断原則](internal/knowledge/SKILL.md)に従います。書く入口は、資料の結論が変わる不足や食い違いを、結果が分かれる一件と根拠を添えて原因に応じた持ち主に返します。[共通の記録](internal/knowledge/references/recording.md#書く側は根拠を引き継ぐ)

資料の決まりと合わない一件が見つかったら、決まりの識別子と、どう食い違うかの一文を、その資料を書く入口に渡します。決まりを直すか、どう直すか、持ち主に問うかは[食い違いの扱い](internal/knowledge/references/recording.md#食い違いを受けて決まりを直すか決める)で決めます。

これらの資料は、業務上の期待結果とその確かめ方を扱います。公開操作の入出力、本人確認の方法と守る損失、品質水準と規模、既存データの移行手順、人とソフトウェアの分担、画面表示や実装は、それぞれの設計を担う側が決めます。[資料が決める業務上の結果](internal/knowledge/SKILL.md#資料が決める業務上の結果)

## 資料の書式と検査

各テンプレートの固定節を残すと、検討した観点を読み手がたどれます。当てはまらない節には `該当なし。<理由>` の一行を置きます。BDD は、資料の集まり全体で一意な `BDD-<業務領域>-<番号>` の ID、別資料を指すリンクと ID、Given・When・Then の構造（Given と Then の後に And で一行に一つずつ事実を続け、When は一つの出来事だけにする）を共通にします。クエリのデータ表は後続処理が読み取れる書式で示します。[BDD と採番](internal/knowledge/references/bdd-format.md)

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
