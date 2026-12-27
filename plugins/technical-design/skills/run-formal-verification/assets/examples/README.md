# 見本の分かれ方

問いの近いモデルを読む。どれも Quint である。何を根拠に検証し、どの保証を外すと何が破れたかは、同じディレクトリの資料にある。

| モデルの作り方 | 見本 |
|---|---|
| 条件、状態、失敗を一度だけ書き、パターンを値の違いで表して比べる | [入口での判定](<../../../../internal/worked-examples/examples/電子チケット/形式検証/入口での判定の比較.qnt>)、[知らせのまとめ方](<../../../../internal/worked-examples/examples/経費精算/形式検証/知らせのまとめ方の比較.qnt>)、[時間の押さえと代金の受け取り](<../../../../internal/worked-examples/examples/レンタルスペース/形式検証/時間の押さえと代金の受け取りの比較.qnt>) |
| 問い合わせが届く一歩と、答えが返る一歩を分け、応答の喪失と再送を起こす | [オンライン入場の応答の喪失](<../../../../internal/worked-examples/examples/電子チケット/形式検証/オンライン入場の応答の喪失.qnt>) |
| 止まっていた処理が、後から動き出す | [振込の頼み直し](<../../../../internal/worked-examples/examples/レンタルスペース/形式検証/振込の頼み直し.qnt>) |
| ページごとに読み、記録とカーソルの確定を分ける | [明細の取り寄せの中断](<../../../../internal/worked-examples/examples/経費精算/形式検証/明細の取り寄せの中断.qnt>)、[予定表の取り込み](<../../../../internal/worked-examples/examples/レンタルスペース/形式検証/予定表の取り込み.qnt>) |
| 復元点へ戻し、消えた記録を照合してから再開する | [電子チケット](<../../../../internal/worked-examples/examples/電子チケット/形式検証/復元の後の再開.qnt>)、[経費精算](<../../../../internal/worked-examples/examples/経費精算/形式検証/復元の後の再開.qnt>)、[レンタルスペース](<../../../../internal/worked-examples/examples/レンタルスペース/形式検証/復元の後の再開.qnt>) |
| 一か所ずつの書き込みの間に、機器が壊れる | [端末と媒体の故障](<../../../../internal/worked-examples/examples/電子チケット/形式検証/端末と媒体の故障.qnt>) |
