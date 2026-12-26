# 見本の分かれ方

**探す反例の種類が変わると、別の見本にする。** 構造の中に矛盾した組み合わせが作れるかと、操作の並びで保証が破れるかは、別の問いである。前者は一つの状態を見れば答えが出るので、状態の集合を探索する道具で書く。後者は並びをたどらないと出ないので、時間を持つ道具で書く。

**業務領域は軸にしない。** 講座の予約の二つは、同じ題材で問いの違いだけを見せる。

| 分ける条件 | 道具 | 見本 |
|---|---|---|
| 一つの状態の中に、決まりが許さない組み合わせを作れるか | Alloy | [予約の一生](reservation.als) |
| 操作の並びによって、保証が破れる順序があるか | Quint | [同じ枠への同時予約](slot.qnt) |
| 上限を超えることと、空いているのに断ることを、別々の性質として問うか | Quint | [直す前](../../../../internal/worked-examples/examples/業務領域/INN-RESERVATION/部屋の取り合い_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/業務領域/INN-RESERVATION/部屋の取り合い.qnt)、[範囲](../../../../internal/worked-examples/examples/業務領域/INN-RESERVATION/検証の範囲.md) |
| 業務領域の内部を捨て、またぐ所の安全性・保存・収束を別々の性質として問うか | Quint | [直す前](../../../../internal/worked-examples/examples/業務連携/締めと訂正_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/業務連携/締めと訂正.qnt)、[範囲](../../../../internal/worked-examples/examples/業務連携/検証の範囲.md) |
