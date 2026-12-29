# 見本の分かれ方

Quint のモデルと、記録された反例を照合する。

| 見どころ | 事業 | 見本 |
|---|---|---|
| 残り1枚への同時申込みで販売上限を超えないか | 電子チケット | [モデル](../../../../internal/worked-examples/examples/電子チケット/形式検証/購入.qnt)、[検証の記録](../../../../internal/worked-examples/examples/電子チケット/形式検証/検証の記録.md) |
| 二つの入口が同じチケットとエリアを同時に受け付けても、中にいるのは一人までか。退場した後は、また入場できるか | 電子チケット | [モデル](../../../../internal/worked-examples/examples/電子チケット/形式検証/入場.qnt)、[検証の記録](../../../../internal/worked-examples/examples/電子チケット/形式検証/検証の記録.md) |
| 二つの振込記録が同時に届いても一件だけ残るか | 経費精算 | [モデル](../../../../internal/worked-examples/examples/経費精算/形式検証/振込の競合.qnt)、[条件を外したモデル](../../../../internal/worked-examples/examples/経費精算/形式検証/振込の競合_直す前.qnt)、[検証の記録](../../../../internal/worked-examples/examples/経費精算/形式検証/検証の記録.md) |
| 取消し後も現在の経費に取り消した額が残るか | 経費精算 | [モデル](../../../../internal/worked-examples/examples/経費精算/形式検証/取消しの反映.qnt)、[条件を外したモデル](../../../../internal/worked-examples/examples/経費精算/形式検証/取消しの反映_直す前.qnt)、[検証の記録](../../../../internal/worked-examples/examples/経費精算/形式検証/検証の記録.md) |
| 二つの予約が清掃時間まで含めて重ならないか | レンタルスペース | [モデル](../../../../internal/worked-examples/examples/レンタルスペース/形式検証/清掃時間の競合.qnt)、[条件を外したモデル](../../../../internal/worked-examples/examples/レンタルスペース/形式検証/清掃時間の競合_直す前.qnt)、[検証の記録](../../../../internal/worked-examples/examples/レンタルスペース/形式検証/検証の記録.md) |
| 0時ちょうどに利用不能を受け付けても締める月の金額を変えないか | レンタルスペース | [モデル](../../../../internal/worked-examples/examples/レンタルスペース/形式検証/締めと全額返金.qnt)、[条件を外したモデル](../../../../internal/worked-examples/examples/レンタルスペース/形式検証/締めと全額返金_直す前.qnt)、[検証の記録](../../../../internal/worked-examples/examples/レンタルスペース/形式検証/検証の記録.md) |
| 更新もキャッシュの削除も終わった後に、古い値が残らないか。どの守りが要るか | 仮の構成 | [Quint のモデル](遅れた読み取りとキャッシュ.qnt)、[結果](../../SKILL.md#例キャッシュの守りを一つずつ外す) |
