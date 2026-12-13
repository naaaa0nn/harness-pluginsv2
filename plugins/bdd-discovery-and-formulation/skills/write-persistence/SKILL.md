---
name: write-persistence
description: 確定した保存事実、論理表、確定範囲を、変更前後の BDD で確かめられる永続化の資料にする。「決めた保存の形を書いて」「競合や中断でも決めた形で約束を守れるか確かめて」に使う。
---

# 永続化を書く

[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って確定した答えと根拠を受け取る。事実の意味や制約は持ち主の資料を参照し、状態不変条件は番号と名前で指す。

## 確定した保存の保証を変更前後で確かめる

残す事実と期間、確定範囲、競合や中断が及ぼす影響は[五つの資料の境界から永続化の知識](../../internal/knowledge/SKILL.md#五つの資料の境界)をたどって照合する。確定した論理表、キー、関係の多重度で表し、保証に関わる変化を Before と After の行で示す。

モデルの反例を反映するときは、確定前に観測した行と値や時計を Given と Before に、結果を変えた確定を When に、根拠で確かめた結果を After に置く。同じ行の変化を確かめる BDD があればその ID を指す。保存する事実、復元できる時点、制約や確定範囲の不足や食い違いは[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。保証を満たす形が導けるか、持ち主の判断が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。

## 論理表と BDD の書式

[テンプレート](assets/templates/command-data-model.md)と[見本](assets/examples/command-data-model.example.md)を参照する。[追記の記法](references/immutable-data-model.md)と[外部処理の BDD](references/technical-process-lifecycle.md)は該当する合意がある場合に使う。

BDD の ID は `BDD-CDM` の種別を使う。固定節、採番、図は[共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。保存後は `scripts/immutable_model.py` に `check <資料の絶対パス>` を渡して構造を検査する。物理設計への申し送りには、保存の保証を実現するために必要な条件を記す。
