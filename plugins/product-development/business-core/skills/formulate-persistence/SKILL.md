---
name: formulate-persistence
description: コマンドの判定根拠と確定範囲を、変更前後の BDD で確かめられる永続化の資料に定式化する。「決めた保存の形を書いて」「競合や中断でも決めた形で要件を満たせるか確かめて」に使う。
---

# コマンド側の永続化を書く

**残さなかった事実は、後から作れない。だから、後で答える問いを先に決め、その答えに要る事実を残す。**

まず業務知識と業務連携の決まりを[業務の対象かを確かめる四つの問い](../../internal/business-scope/SKILL.md#対象かどうかを四つの順に問う)に当て、プロダクトが扱う決まりを見極め、[確定した判断と根拠](../../internal/decisions-and-mismatches/references/answer-states.md)を集める。資料があれば根拠の見出しをリンクする。コマンドの[判定に使う事実、一緒に確定する変更、返す結果](references/command-decisions.md)を決める。操作が重なるか再送されるときは[成立する操作と返す結果](references/concurrent-operation-results.md)、外部処理があるときは[再開・重複防止・説明に必要な記録](references/external-process-records.md)を読む。

## 残すかどうかは、後で答える問いで決める

[後で答えるために残す事実・保存表現・保持期間](references/retained-facts.md#後で必要な答えから保存する事実を決める)を決め、それを表せる[論理テーブルとキー](references/logical-tables.md)を選ぶ。

## 計算した値ではなく、起きた事実を残す

[再計算できる値と、事実として残す値の判断](references/retained-facts.md#再計算できる値は導き伝えた内容は残す)に従う。

## 保存できない一件のために、列を足さない

**どの決まりにも当てはまらない事例では、列や区分を足す前に、業務を決める人に扱いを問う。** 列を足すだけでは資料の書き手が業務の判断まで決めてしまう。業務の判断が決まるまで保存表現を保留する。ほかの不足や資料間の不一致も、[答えと根拠の残し方](../../internal/decisions-and-mismatches/references/answer-states.md)に従って返す。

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
