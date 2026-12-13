# bdd-discovery-and-formulation

**業務がまだ分かっていなければ `discover` から始めます。** 目的や依頼の断片から一件をたどり、誰が何を決め、何を守るかを具体例と反例で確かめます。答えが揃っている論点は、欲しい資料を書く入口に直接渡せます。

## どういう時に使うか

- 「経費が払い戻されるまで、誰が何をしているかを知りたい」なら `discover`。
- 「各部門が何を引き受けるかは合意したので、引き継ぎの前提と期限を資料にして」なら `write-business-collaboration`。
- 「申請を受け付けただけの状態と、利用者が目的を果たした状態を場面に分けて」なら `write-use-case`。
- 「締日時点の残高を返すには、今のデータで足りるか確かめて」なら `write-query-model`。

## 何ができるか

| 入口 | 受け取るもの | 返すもの |
|---|---|---|
| [`discover`](skills/discover/SKILL.md) | 目的か依頼の断片、あれば資料・コード・運用記録・前回の発見記録 | 根拠付きの事実、合意と理由、具体例と反例、未決と影響、未着手 |
| [`write-business-knowledge`](skills/write-business-knowledge/SKILL.md) | 合意した業務の目的・責任・規則、運用記録 | 業務知識。判断の条件と結果、条件を変えた具体例 |
| [`write-business-collaboration`](skills/write-business-collaboration/SKILL.md) | 独立した責任の間で合意した前提・義務・期限 | 誰が何を引き受けるか、相手が期待できる結果、結果が変わる例 |
| [`write-use-case`](skills/write-use-case/SKILL.md) | 合意した利用者の目的、やり取り、観測できる結果 | 目的達成や回復を観測できる場面をまとめたユースケース資料 |
| [`write-persistence`](skills/write-persistence/SKILL.md) | 後で復元・説明・再開するために要る事実と、合意した保存の要求 | 論理テーブル、同時に確定する範囲、競合・中断時の保証と前後の例 |
| [`write-query-model`](skills/write-query-model/SKILL.md) | 合意した取得仕様と、分かっている読み取り元 | 対象・時点・順位・結果の例と、必要な事実を取得できるかを示す照会モデル |

どの執筆入口も、発見記録にある合意を根拠にできます。前提・行為・結果を具体値で記した例は BDD として残せます。たとえば保存では、競合の前後でどの行が残るかを、照会では対象に入る行と境界で外れる行を示します。

## 何をしないか

業務判断の持ち主や、設計で一緒に整合性を守る範囲は `domain-modeling` が設計します。

対象 DB で保証を成立させる制約・索引・分離レベルは `rdb-design` が扱います。

## ほかの plugin との関係

ほかの plugin の成果は、利用者が渡したときに、案件の既存資料と同じように判断の材料にできます。業務知識と具体例は `domain-modeling` に、利用者が観測する結果は `verification-strategy` に、利用場面と規則は画面設計や React 実装に渡せます。

保存の保証と照会の要求は `rdb-design` の物理設計に、コマンド・クエリデータモデルは `go-convention` の実装に渡せます。関連資料が食い違えば、例と影響を添えて判断の持ち主に返します。

## 導入

[リポジトリの導入と更新](https://github.com/naaaa0nn/harness-pluginsv2#導入と更新)に従い、この plugin の名前を指定します。次の例は、リポジトリ内で実行すると、現在の checkout から Claude Code と Codex に導入します。

```bash
repo=$(git rev-parse --show-toplevel)
bash "$repo/install-plugins.sh" --local --plugin bdd-discovery-and-formulation
```

片方の runtime だけを対象にするには、`--runtime claude` または `--runtime codex` を追加します。
