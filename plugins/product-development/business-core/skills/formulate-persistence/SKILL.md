---
name: formulate-persistence
description: 永続化の資料を書く。選んだテーブルで、競合・再送・中断でも成り立つ条件を示す。コマンドの判定根拠と確定範囲を、変更前後の BDD で確かめられるように定式化する。テーブルの形をまだ決めていなければ、先に `design-tables` を使う。「決めた保存の形を書いて」「競合や中断でも決めた形で要件を満たせるか確かめて」に使う。
---

# コマンド側の永続化を書く

**操作が重なっても、二度届いても、途中で止まっても何が成り立つかを、選んだテーブルの行で確かめられるように書く。**

## テーブルの形は、書く前に決めておく

**この skill は、選んだ形を資料に書く。形を選び直さない。** テーブルの一覧、ER 図、設計意図がそろっていなければ、[概念を見出して、テーブルの形を選ぶ skill](../design-tables/SKILL.md) で先に決める。残す事実、計算して求める値、リソースかイベントかの種類、行の見分け方も、そこで決まる。すでに形があるときも、[残す事実が、後で答える問いに足りるか](../design-tables/SKILL.md#残す事実は後で答える問いから決める)を確かめる。

受け取った形は、テンプレートの「記録する事実と時点」と「論理テーブル」に書く。設計意図は「記録する事実と時点」に置く。[どの事実をいつまで残すか](references/persistence-document-format.md#保持期間は説明と照合に要る期間から決める)を足し、[ほかの資料のテーブルの指し方と命名](references/logical-tables.md)に従う。

書いている途中で、決まりのとおりに保存できない一件か、どの決まりにも当てはまらない一件が見つかったら、列や区分を足さずに[案を崩す段](../design-tables/SKILL.md#6-案を崩しにいき最後に-db-の都合を当てる)へ戻る。ほかの不足や資料間の不一致は、[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)に従って返す。

## 判定の根拠と、一緒に確定する範囲を決める

業務知識と業務連携の決まりを[業務の対象かを確かめる四つの問い](../../internal/business-scope/SKILL.md#対象かどうかを四つの順に問う)に当て、プロダクトが扱う決まりを見極め、[確定した判断と根拠](../../internal/decisions-and-mismatches/references/answer-states.md)を集める。資料があれば根拠の見出しをリンクする。コマンドの[判定に使う事実、一緒に確定する変更、返す結果](references/command-decisions.md)を決める。操作が重なるか再送されるときは[成立する操作と返す結果](references/concurrent-operation-results.md)、外部処理があるときは[再開・重複防止・説明に必要な記録](references/external-process-records.md)を読む。

## 制約ごとに満たす条件と違反が起きる実行順序を書く

**満たす条件と、それを欠くと違反が起きる順序を書き切り、どう守るかは選ばない。** DB の制約の種類、ロック、分離レベル、楽観ロック、書き込み元の一元化は、名前も書かない。楽観ロックだけに使う列も、並行制御の実装に属するため、永続化の資料に載せない。固定すると、結果が同じ方式への変更にも業務の合意が要る。一つの DB の中の守り方は主に実装で選び、目標値か部品の分け方が変わる時だけ技術設計で決める。DB をまたぐ守り方と、容量、配置、復旧は技術設計で決める。型の長さや精度、インデックスは DB のスキーマで、SQL は実装で決める。

[業務制約の条件と適用範囲](references/constraint-coverage.md)を決め、[制約が破れる実行順序](references/show-violating-orders.md)を示す。

## 資料にして返す

[テンプレート](assets/templates/command-data-model.md)を使い、[書式](references/persistence-document-format.md)に従って書く。書く前に、守りたいことがいちばん近い例を表から一つ選び、ほかの例とまとめずに、その path だけを開く。近いものが無ければ、荷物の預かりを選ぶ。例は書き方だけを示すので、例の決まりやテーブルを持ち込まない。

| 守りたいこと | 例 |
|---|---|
| 一つの場所や物を、同時に二つの件が使わない | [荷物の預かり](assets/examples/荷物の預かりの永続化.md) |
| 何件もの合計や件数が、上限を超えない | [米の共同購入](assets/examples/米の共同購入の永続化.md) |
| 複数の行が、原子的に確定する | [電気代の分担](assets/examples/電気代の分担の永続化.md) |
| 後から直しても、前の値と理由が残る | [ゴールの記録](assets/examples/ゴールの記録の永続化.md) |

永続化の資料の絶対パスを[検査](scripts/immutable_model.py)の `check` に渡し、書式と参照を確認する。業務制約がリンク先の業務上の決まりを満たすかは、書き手が読んで確かめる。

[同じ一件で保証を照合し](../../internal/document-consistency/SKILL.md#同じ一件で保証と次の判断の前提を照合する)、[資料の参照方向を確かめ](../../internal/document-boundaries/references/evidence-and-references.md#資料から検証を指さない)、[改訂で確かめたことを報告](../../internal/document-consistency/references/report-confirmation.md)する。実装方法をまだ設計していなければ、条件を実現できるかは未確認と報告する。
