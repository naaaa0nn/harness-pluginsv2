---
name: verify-with-model
description: 仕様や設計を形式モデルに写して反例を探し、どの決まりとどの一件が食い違うかを根拠とともに示す。形式検証の要否と Alloy・Quint の選択、形式モデルの作成・実行・修正、同じ問いを保った高速化を頼まれたときに使う。
---

# 形式モデルで反例を探し、決まりとの食い違いを示す

満たす性質、その根拠、設計が許す状態・操作、前提、形式モデルの置き場を受け取る。[証拠の四原則](../../internal/evidence-conditions/SKILL.md) を仕様の段階に当てる。

1. どんな観測が反例かを定め、[反例を生む条件で手法を選ぶ](../../internal/formal-model/references/choose-method.md)。手法の選択だけを頼まれた場合は、選択と理由を返す。

小さく動く見本は、予約の一生を [reservation.als](assets/examples/reservation.als)、同じ枠への同時予約を [slot.qnt](assets/examples/slot.qnt) に置く。
2. 合意から満たす性質を、設計から許す状態と操作を導き、それぞれ根拠の箇所を[形式モデルの側に注記する](../../internal/evidence-conditions/SKILL.md#検証から仕様を指す)。保存設計を検証するときは、[保存と業務の対応](references/persistence-correspondence.md)を調べる。
3. 関係の組み合わせは [Alloy](../../internal/formal-model/references/alloy.md)、主体ごとの状態や実行列は [Quint](../../internal/formal-model/references/quint.md) の資料を使う。時間が課題なら [同じ問いを保つ高速化](../../internal/formal-model/references/speed-up.md) を使う。
4. 自分のモデルにも [検出力の点検](../../internal/detection-power/SKILL.md) を当てる。前件に届く例を出して、検査ごとの期待と結果を照合する。
5. 探索で見つけた振る舞いを根拠と照合する。反例は[不一致の一件](../../internal/evidence-conditions/SKILL.md#期待との不一致を返す)として返し、違反の判定は[合意が定める結果](../../internal/evidence-conditions/SKILL.md#合意が定める結果)に従う。

設計に根拠のある制約を前提に置き、検査する性質は主張として書く。前件への到達は検査と同じ範囲で調べ、形式モデルの一歩は設計で一度に確定する単位に合わせる。完了の義務がある場合は進行に要る環境の保証を明らかにし、待ち続ける実行を調べる。高速化は、元の前提、性質、検査の集合と範囲を保って比較する。

根拠を注記した形式モデルと、共通の報告の形で検査ごとの例・反例と範囲、不一致の一件を返す。実装で確かめる場面には、初期条件、操作と割り込みの順、応答、確定後の観測、省いた条件を渡す。

前提や確定の単位で結論が変わり得るときは、候補ごとの結果の違いと、決まっていない前提を返す。未実行、異常終了、時間切れは不明とする。同じ問いを保てたと示せない高速化は採用を保留する。形式モデルの改訂や実行では [変更を止める条件](../../internal/evidence-conditions/SKILL.md#変更を止める条件) に従う。
