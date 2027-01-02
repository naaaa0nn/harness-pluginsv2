---
name: formal-model
description: 形式モデルで反例を探すときの道具の選び方、モデル自体の確かめ方、結果の記録を定める内部判断。業務の決まりの検証と、技術設計の検証に共通する。
---

# 形式モデルで反例を探す

**形式検証が答えるのは「それが起こりうるか」だけである。** 起きてよいかは、業務の決まりか、設計が満たす要件が決める。以下では、どちらも「決まり」と呼ぶ。検証の対象と対象外は、この資料を参照する各 skill が定める。

## 業務の決まりの検証と、設計の検証を分ける

[形式検証で仮定すること](references/scope-and-assumptions.md)を読み、調べる決まりと設計を分ける。

## 道具は、反例を生む条件で選ぶ

[反例を生む条件で道具を選ぶ](references/choose-method.md)に従い、問いごとに Alloy か Quint を選ぶ。どちらでも、並行する操作は[読み取りと確定を別の遷移にする](references/model-steps.md)。書き方は [Alloy 6](references/alloy.md) と [Quint](references/quint.md)、実行方法は [Alloy の実行](references/alloy-execution.md) と [Quint の実行](references/quint-execution.md#検査を実行する)に従う。

## 検証を省けるのは、決める人が失うものを引き受けた時だけである

順序か組み合わせで結果が変わるなら、[検証を省ける条件](references/scope-and-assumptions.md#検証を省けるのは決める人が失うものを引き受けた時だけである)を満たす場合だけ省く。

## 赤から始める

**新しく決まりや守りを選ぶときは、それが無い状態で、防ぎたい結果が起きる順序を先に見る。** 狙った違反が出ることを赤と呼ぶ。その一件を防ぐものを足し、同じ順序で防げることを確かめる。引き受けるのは、足すたびに確かめ直す手間である。決まりや守りがそろった案を受け取ったときは、[一つずつ外して赤を見る](references/check-detection.md)。

**守りを外しても赤が出ないだけでは、その守りを要らないと判断しない。** [違反が出ない理由と守りごとの確かめ方](../verification-principles/references/why-checks-miss-violations.md)に従う。

## モデル自体を検証する

**「違反なし」を信じるには、モデルが資料と同じことを表す証拠と、検査が違反を見つける証拠の、両方が要る。** [モデルと検査を信頼できる証拠](references/model-evidence.md)を、既存モデルを受け取った場合も確かめる。

## 前提を足して反例を消さない

[前提を足してよいか](references/model-evidence.md#前提を足して反例を消さない)を、決まりと設計に照らして判断する。

## 記録を、決まった形で残す

[形式検証の結論と再実行の記録](references/record-verification.md)に従い、試す範囲、未検証の範囲、実行結果と根拠を残す。

## 日々の検査で探索範囲を広げる

**同じ条件で完了した有界検査を繰り返しても、調べる範囲は変わらない。** 日々の検査を組むときは、[実行器ごとの広げ方と、記録すること](references/widen-search.md)に従う。

## 実装とモデルの答えを比べる

実装のテストを作るときは[モデルが出した期待結果を照合する](references/model-based-testing.md)。同時に動く操作があるなら、[実装の実行記録をモデルに照らす](references/check-recorded-run.md)。実装で起きた失敗を切り分けるときは[観測した操作列をモデルで再生する](references/replay-implementation-failure.md)。

## 決まりを変えたときに、答えが変わる場面を調べる

変えたい場面だけが変わったかは、[新旧の決まりで答えが変わる場面を列挙して](references/compare-rule-versions.md)確かめる。

## 検証に時間がかかる場合

[確かめる強さを保って速くする](references/speed-up.md)と[形式モデルをファイルに分ける](references/model-split.md)に従う。
