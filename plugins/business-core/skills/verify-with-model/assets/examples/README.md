# 見本の分かれ方

**探す反例の種類が変わると、別の見本にする。** 構造の中に矛盾した組み合わせが作れるかと、操作の並びで保証が破れるかは、別の問いである。前者は一つの状態を見れば答えが出るので、状態の集合を探索する道具で書く。後者は並びをたどらないと出ないので、時間を持つ道具で書く。

**業務領域は軸にしない。** 講座の予約の二つは、同じ題材で問いの違いだけを見せる。

| 分ける条件 | 道具 | 見本 |
|---|---|---|
| 一つの状態の中に、決まりが許さない組み合わせを作れるか | Alloy | [予約の一生](reservation.als) |
| 操作の並びによって、保証が破れる順序があるか | Quint | [同じ枠への同時予約](slot.qnt) |
| 誰で数えるかを変えると、上限を超える組み合わせが作れるか | Alloy | [直す前](../../../../internal/worked-examples/examples/電子チケット/業務領域/チケットの購入/形式検証/一人の枚数_直す前.als)、[直した後](../../../../internal/worked-examples/examples/電子チケット/業務領域/チケットの購入/形式検証/一人の枚数.als)、[範囲](../../../../internal/worked-examples/examples/電子チケット/業務領域/チケットの購入/形式検証/形式検証の範囲.md) |
| 届く順をすべて試しても、結果が一つに決まるか。証拠がそろう前に決めると、誰を誤って責めるか | Quint | [直す前](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場の精算/形式検証/記録と数え方_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場の精算/形式検証/記録と数え方.qnt)、[範囲](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場の精算/形式検証/形式検証の範囲.md) |
| 防げないものが残るとき、全体の数から何が言え、何が言えないか。使えない照らし方も示す | Quint | [直す前](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場と退場/形式検証/判子と記録_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場と退場/形式検証/判子と記録.qnt)、[範囲](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場と退場/形式検証/形式検証の範囲.md) |
| 記録が遅れても落ちても、入れ子の状態が食い違わないか。食い違ったときに、人が救えるか | Quint | [直す前](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場と退場/形式検証/エリアと退場_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場と退場/形式検証/エリアと退場.qnt)、[範囲](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場と退場/形式検証/形式検証の範囲.md) |
| 疑いの見逃しと、誤った疑いを、別々の性質として問うか | Quint | [直す前](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場の精算/形式検証/離れた入口の時間差_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場の精算/形式検証/離れた入口の時間差.qnt)、[範囲](../../../../internal/worked-examples/examples/電子チケット/業務領域/入場の精算/形式検証/形式検証の範囲.md) |
| 上限を超えることと、空いているのに断ることを、別々の性質として問うか。上限そのものが下がっても片付くか | Quint | [直す前](../../../../internal/worked-examples/examples/ホテル予約/業務領域/宿泊の予約/形式検証/部屋と簡易ベッド_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/ホテル予約/業務領域/宿泊の予約/形式検証/部屋と簡易ベッド.qnt)、[範囲](../../../../internal/worked-examples/examples/ホテル予約/業務領域/宿泊の予約/形式検証/形式検証の範囲.md) |
| 業務領域の内部を捨て、またぐ所の安全性・保存・収束を別々の性質として問うか。収束は、前提を外すと破れることも示す | Quint | [直す前](../../../../internal/worked-examples/examples/電子チケット/業務連携/形式検証/離れた入口の記録_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/電子チケット/業務連携/形式検証/離れた入口の記録.qnt)、[範囲](../../../../internal/worked-examples/examples/電子チケット/業務連携/形式検証/形式検証の範囲.md) |
| 取り消せない行いと、取りやめの知らせがすれ違っても、両側の答えがそろうか | Quint | [直す前](../../../../internal/worked-examples/examples/産地直送の通販/業務連携/形式検証/取りやめと出荷_直す前.qnt)、[直した後](../../../../internal/worked-examples/examples/産地直送の通販/業務連携/形式検証/取りやめと出荷.qnt)、[範囲](../../../../internal/worked-examples/examples/産地直送の通販/業務連携/形式検証/形式検証の範囲.md) |
