---
name: formal-model
description: 形式モデルで反例を探すときの道具の選び方、モデル自体の確かめ方、結果の記録を定める内部判断。業務の決まりの検証と、技術設計の検証に共通する。
---

# 形式モデルで反例を探す

**形式検証が答えるのは「それが起こりうるか」だけである。** 起きてよいかは、業務の決まりか、設計が満たす要件が決める。以下では、どちらも「決まり」と呼ぶ。検証の対象と対象外は、この資料を参照する各 skill が定める。

- **対象を分ける。** 業務の決まりの検証か設計の検証かで、[仮定してよいこと](references/scope-and-assumptions.md)が違う。順序か組み合わせで結果が変わる問いを省けるのは、[決める人が失うものを引き受けた時](references/scope-and-assumptions.md#検証を省けるのは決める人が失うものを引き受けた時だけである)だけである。
- **道具を選ぶ。** [反例を生む条件](references/choose-method.md)から、問いごとに [Alloy 6](references/alloy.md)（[実行](references/alloy.md#cli-で対象の検査を走らせる)）か [Quint](references/quint.md)（[実行](references/quint.md#検査を実行する)）を選ぶ。並行する操作は、どちらでも[読み取りと確定を別の遷移にする](references/model-steps.md)。
- **ファイルを分ける、速くする。** [形式モデルをファイルに分ける](references/model-split.md)、[確かめる強さを保って速くする](references/speed-up.md)に従う。
- **結果を残す。** [結論と再実行の記録](references/record-verification.md)に、試した範囲、未検証の範囲、結果と根拠を残す。

## 赤から始める

**新しく決まりや守りを選ぶときは、それが無い状態で、防ぎたい結果が起きる順序を先に見る。** 狙った違反が出ることを赤と呼ぶ。その一件を防ぐものを足し、同じ順序で防げることを確かめる。引き受けるのは、足すたびに確かめ直す手間である。決まりや守りがそろった案を受け取ったときは、[一つずつ外して赤を見る](references/check-detection.md)。

**守りを外しても赤が出ないだけでは、その守りを要らないと判断しない。** [違反が出ない理由と守りごとの確かめ方](../verification-principles/references/why-checks-miss-violations.md)に従う。

## モデル自体を検証する

**「違反なし」を信じるには、モデルが資料と同じことを表す証拠と、検査が違反を見つける証拠の、両方が要る。** [モデルと検査を信頼できる証拠](references/model-evidence.md)を、既存モデルを受け取った場合も確かめる。反例を消すために前提を足さない（[足してよい前提](references/model-evidence.md#前提を足して反例を消さない)）。

## モデルを使い続ける

- 実装のテストには、[モデルが出した期待結果](references/model-based-testing.md)を使う。同時に動く操作があるなら、[実装の実行記録をモデルに照らす](references/check-recorded-run.md)。
- 実装で起きた失敗は、[観測した操作列をモデルで再生する](references/replay-implementation-failure.md)。
- 決まりを変えたら、変えたい場面だけが変わったかを、[新旧で答えが変わる場面を列挙して](references/compare-rule-versions.md)確かめる。
- 日々の検査では、[探索範囲を広げる](references/widen-search.md)。同じ条件で完了した有界検査を繰り返しても、調べる範囲は変わらない。
