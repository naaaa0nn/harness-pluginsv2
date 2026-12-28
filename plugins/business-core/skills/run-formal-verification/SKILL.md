---
name: run-formal-verification
description: 業務の決まり、保存の保証、業務領域の間の取り決めについて、確かめたい問いを Alloy か Quint のモデルにして動かし、決まりに違反する操作の順序や組み合わせを見つけ、元の決まりを直して確かめ直す。「形式検証を実行して」「このモデルを直して」「反例が出る順序を探して」「モデルの検査が遅い」「反例なしという報告を信じてよいか」と頼まれたときに使う。何を検証するかだけを決める依頼は `formulate-formal-verification` を使う。
---

# 形式モデルを動かし、決まりへの違反を探す

確かめる問い、根拠になる決まり、違反とみなすこと、起こりうる操作、試す範囲を、渡された資料、モデル、コード、依頼、業務を知る人の答えから集める。何を検証し、何をほかの方法で確かめるかは、[`formulate-formal-verification`](../formulate-formal-verification/SKILL.md) の先頭の二つの表が定める。検証の記録に無い問いは、記録に加えてから始める。記録が無ければ[記録の形](../../internal/formal-model/SKILL.md#記録を決まった形で残す)で作る。

1. 問いごとに、決まりから性質を、起こりうる操作から状態と遷移を書く。[期待の取り方と、決まりの名乗り方](../../internal/verification-principles/SKILL.md)に従う。保存の形を検証するときは、[保存と業務の対応](references/persistence-correspondence.md)を確かめる。
2. 決まりを守らない形で違反が見つかり、決まりどおりの形で見つからないことを示す。書き方、実行、高速化は[形式モデルの共通判断](../../internal/formal-model/SKILL.md)に従う。
3. [モデル自体を検証する](../../internal/formal-model/SKILL.md#モデル自体を検証する)。
4. 違反かどうかを[合意が定める結果](../../internal/decisions-and-mismatches/references/return-mismatches.md#合意に基づく合否の判定)で判定する。範囲の外で見つけた違反も扱う。
5. **[見つけたことを、元の資料へ返して直し](../../internal/verification-principles/references/process.md#検証で見つかった問題の対応先)、直した決まりで確かめ直す。** 直すときは[決まりの直し方](../../internal/document-consistency/references/resolve-mismatches.md)と、その資料を作る入口に従う。元の資料を直す依頼でなければ、[一件と直す案](../../internal/decisions-and-mismatches/references/return-mismatches.md#不一致の報告内容と報告先)を決める人に渡し、元の決まりに「未決」を残す。
6. 結果を `検証の記録.md` に、決まりを採るかを決める人に渡すことを `<名前>の形式検証.md` に、[記録の形](../../internal/formal-model/SKILL.md#記録を決まった形で残す)で書き、[`formulate-formal-verification`](../formulate-formal-verification/SKILL.md) の検査をもう一度通す。

問いの種類ごとの小さなモデルは[見本](assets/examples/README.md)にある。

## 業務領域の間では、三つの性質を確かめる

各業務領域の決まりが正しいことを前提に、操作の順序、通知の遅れ、拒否がどう組み合わさっても、次が成り立つかを確かめる。

1. 許さない組み合わせに到達しない。
2. 新しい操作が止まれば、途中の状態は有限の手数で終わる。デッドロックと、取消を繰り返して終わらないライブロックを探す。
3. 通知がどの順に届いても、すべて処理し終えた後の二つの業務領域の答えが食い違わない。

モデルには、次の三つが要る。二つ目と三つ目は、実際に起きる実行例を一つずつ出す。

1. 各業務領域の遷移は、自分の状態と、届いた通知だけを読む。
2. 取消と精算に、断られる場合と、間に合わない場合がある。
3. 通知は、送る一歩と届く一歩が分かれ、遅れ、順序の入れ替わり、重複、拒否が起こりうる。通知がいつか届くことを前提に置けるのは、それを定めた合意があるときだけである。

## 変更を止める条件と、返すもの

元の資料とモデルの改訂では[変更を止める条件](../../internal/decisions-and-mismatches/references/return-mismatches.md#変更を止める条件)に従う。直した決まりと確かめ直した結果、答えを待つ一件、未確認を返す。実装で確かめる必要がある場面には、初期条件、並行する操作の実行順序、応答、確定後に観測できる結果、モデルから省いた条件を返す。
