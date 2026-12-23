---
name: verify-implementation
description: 実装済みの対象版が合意した約束を満たすかを観測し、受入の判定を返す。「この変更を引き渡せるか」「緑だが受け入れるには十分か」と頼まれたときに使う。
---

# 対象版の証拠で受入を判断する

合意した仕様と業務例、対象版と構成、変更範囲、テストと差分、実行記録、あればモデルで分かった場面を受け取る。[証拠の四原則](../../internal/evidence-conditions/SKILL.md) を実装後に当てる。

1. 受入条件と変更で破れ得る既存の約束を数え、検査の前提・操作・観測に対応づける。受入条件の一覧が無ければ、合意した仕様から約束を数える。期待を合意までたどる。
   [コミットごとの検査の差分](references/evidence-scope.md#コミットごとの検査の差分) を照合する。
2. [検出力の点検](../../internal/detection-power/SKILL.md) を対象版の検査と実行記録に当てる。判断を左右する証拠が足りなければ、その観測に絞って検査を加えて実行する。
3. 追加で得た証拠も手順 2 の基準で照合する。観測した結果の判定には [合意が定める結果](../../internal/evidence-conditions/SKILL.md#合意が定める結果) を当てる。

受入は [共通の報告](../../internal/evidence-conditions/SKILL.md#報告) の判定基準に従う。違反の再現条件と不足する観測を、人が決めること、約束ごとの証拠、検査の差分と再実行の手順とともに返す。

検査の追加や実行では [変更を止める条件](../../internal/evidence-conditions/SKILL.md#変更を止める条件) に従う。実装や仕様の修正が必要なら、[不一致の出所](../../internal/evidence-conditions/SKILL.md#期待との不一致を返す)を分けて[決まりへ戻し](../../internal/evidence-conditions/SKILL.md#反例を決まりへ戻す)、原因と修正条件を持ち主へ返す。
