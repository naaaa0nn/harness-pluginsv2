---
name: write-query-model
description: 状態を変えないクエリの取得仕様と読み取り元を照らし合わせ、結果の BDD と、必要な事実を読めるかをクエリの資料にする。「クエリで何が返るかを書いて」「決めた結果を手元のデータから導けるか確かめて」に使う。
---

# クエリの資料を書く

[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って確定した取得仕様と、あれば読み取り元を受け取る。誰のどの判断に使う結果か、どの時点の答えをどの鮮度で返すかを資料に示す。取得結果が変わる条件と読み取り元から導ける範囲は[五つの資料の境界からクエリの知識](../../internal/knowledge/SKILL.md#五つの資料の境界)をたどって照合する。

## 取得の契約と導出できる範囲を確かめる

確定した取得結果の境界を BDD にし、結果を変える業務の決まりは持ち主の資料を指す。必要な事実や読み取り元の不足は[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。取得仕様の照合で足りるか、新たな契約が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。

## 取得結果と読み取り元の書式

[テンプレート](assets/templates/query-data-model.md)を使う。BDD の ID は `BDD-<業務領域>-<番号>` で、番号は業務領域で使っている最大の次を使う。固定節、採番、図は[共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

## 見本

分ける条件が合う見本だけを読み、判断の確かめ方を使う。見本固有の条件や結果は写さない。

| 題材 | 分ける条件 | 見本 |
|---|---|---|
| 図書館の貸出 | 本人の未返却貸出だけを、返却期限と貸出時刻で並べる | [対象で絞った一覧](../../internal/knowledge/examples/write-query-model/ordered-outstanding-loans.md) |
| 倉庫の出荷と集荷 | 運送会社に元の明細番号で尋ね、受付・拒否・不明を区別する | [所与の読み取り元](../../internal/knowledge/examples/write-query-model/carrier-confirmation.md) |
| 講座の予約 | 定員からその開催回で成立済みの予約だけを引く | [空席の集計](../../internal/knowledge/examples/write-query-model/vacancy-count.md) |
| 購買申請の承認 | 確定直後の承認結果を確かめる。発注可否は同じ申請への調達の回答で確かめる | [確定後の鮮度](../../internal/knowledge/examples/write-query-model/read-after-approval.md) |
| 申込フォームの定義 | 回答開始時の版が必要だが、回答番号から版を特定できるか未決である | [読むべき事実が未確定](../../internal/knowledge/examples/write-query-model/started-form-version.md) |
| 研究助成の選考 | 同順位や取得途中の確定があっても、一回の点検を続ける。本人への説明には、事務局が同じ申請の結果と理由を取得する | [安定した順序と分割取得](../../internal/knowledge/examples/write-query-model/stable-decision-pages.md) |
| 部署宛てのお知らせ | 人事と広報の事実を揃え、本人の0件と資格のない要求の拒否を区別する | [複数の持ち主と閲覧資格](../../internal/knowledge/examples/write-query-model/eligible-announcements.md) |
| 部署宛てのお知らせ | 同じ過去時点の所属を、当時と訂正後の知識で説明する | [過去の時点と訂正](../../internal/knowledge/examples/write-query-model/as-of-with-correction.md) |

## 完了条件

保存先の絶対パスを [クエリの検査](scripts/query_model.py) の `check` に渡して構造を検査する。取得仕様と導出できる範囲を本文と表で照合する。

[同じ一件で保証と次の判断の前提を照合する](../../internal/knowledge/SKILL.md#同じ一件で保証と次の判断の前提を照合する)。資料が[検証を指さない](../../internal/knowledge/SKILL.md#資料から検証を指さない)ことを確かめ、改訂結果は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って報告する。
