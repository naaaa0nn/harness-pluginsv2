# development-convention

**言語に共通する実装の進め方と責務の置き場を定め、合意済みの振る舞いをコードとテストで守る plugin です。**

## どういう時に使うか

どこに判断を置くか、どこから実装を始めるか、既存の不具合をどこで直すかを決めたいときに使います。

- 「複数の記録が関わる更新で、どこが条件を判定し、どこで確定するか決めて」なら `apply-layer-convention`。
- 「合意した公開契約から、受け入れテストを起点にこの場面を実装して」なら `develop-inside-out`。
- 「この公開関数が今の要求に必要か確かめて」なら `apply-yagni`。
- 「同じ不具合が別の呼び出し方でも起きる。再現して根本原因を直して」なら `fix-root-cause`。
- 「外から呼べる入口を洗い出し、認証と利用上限を入口ごとに宣言して」なら `protect-entry-points`。

似た依頼では、欲しい成果に応じて入口を選びます。

- 「Go の RPC と起動時の組み立てを書いて」なら `go-convention`。
- 「今のクラウド構成で、運用権限や鍵の扱いを分析して」なら `security-design`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`apply-layer-convention`](skills/apply-layer-convention/SKILL.md) | 対象処理の業務判断、設計、既存コード | 実装パターン、責務と依存方向、同時に確定する範囲と失敗を閉じ込める方針 |
| [`develop-inside-out`](skills/develop-inside-out/SKILL.md) | 確定した業務・設計資料、対象場面、API の公開契約 | 先に失敗を確認した受け入れテスト、内側から各層で検証した実装 |
| [`apply-yagni`](skills/apply-yagni/SKILL.md) | 現在の業務・モデル・利用場面の資料、それを写したテスト、公開シンボル | 今の要求から必要と説明できる公開面と、不要と判定した公開面 |
| [`fix-root-cause`](skills/fix-root-cause/SKILL.md) | 症状の報告、期待結果の根拠、実装と呼び出し経路 | 再現テスト、原因を共有する一か所の修正と検証結果 |
| [`protect-entry-points`](skills/protect-entry-points/SKILL.md) | 対象リポジトリ、保存先。あれば品質要求や追加資料 | 外部から呼べる入口ごとの保護の宣言、無防備な入口や未決の報告 |
| [`write-readable-code`](skills/write-readable-code/SKILL.md) | 対象コード、業務の語と根拠、テストの目的 | 業務の言葉で名前・コメントを整えたコード。テストの都合で実装の責務を変えずに扱う |

内側から実装するときは、一つの利用場面と公開契約から受け入れテストを書き、意図した理由で失敗することを観測します。そのうえで、下の層が通ってから次の層へ進みます。

## 何をしないか

業務ルールの確定は `bdd-discovery-and-formulation`、API の公開契約や受け入れの場面の設計は `verification-strategy` が扱います。同 plugin の `design-property-placement` が示す性質ごとの持ち場とテストは、実装する責務の確認に使えます。

言語に固有の型、テスト、配置の実装には `go-convention` または `react-convention` を使えます。入口の保護の宣言を作る依頼と、その宣言をコードに反映する依頼は別です。

## ほかの plugin との関係

確定した業務知識、ドメインモデル、DB の物理設計、公開契約を根拠にできます。

実装パターンと層の進め方は `go-convention` に、入口の保護の宣言はその入口を変える `react-convention` の作業にも渡せます。

各 plugin は個別に使えます。案件で揃えた資料も入力にでき、どの成果を次の仕事へ渡すかは案件側で決めます。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin development-convention
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
