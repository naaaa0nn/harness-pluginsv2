---
name: write-use-case
description: 合意した利用者の目的とやり取りを、観測できる結果で確かめられるユースケース資料にする。「利用者の目的と流れを書いて」「このやり取りを場面に落として」に使う。
---

# 利用者の目的とやり取りを書く

確定した答えと根拠を[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って受け取る。目的の区切り、受付から達成までの観測、未達と回復の条件は[五つの資料の境界からユースケースの知識](../../internal/knowledge/SKILL.md#五つの資料の境界)をたどって照合する。

[テンプレート](assets/templates/user-journey-bdd.md)に沿って書き、次にできることや結果が切り替わる場面を BDD にする。BDD の ID は `BDD-<業務領域>-<番号>` で、番号は業務領域で使っている最大の次を使う。固定節、採番、図は[共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。

開始・達成・回復の答えが変わる不足や食い違いは[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。照合で足りるか、当事者の判断が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。

## 見本

条件が合う見本だけを読み、見本固有の条件や結果は写さない。

| 題材 | 分ける条件 | 見本 |
|---|---|---|
| 部署宛てのお知らせ | 本人は指定した場で有効な通知設定を確かめられる。通知がオフでも、異動の発効時に閲覧対象が切り替わる | [その場で達成](../../internal/knowledge/examples/write-use-case/immediate-setting.md) |
| 図書館の貸出 | 0件を含む結果を知ることで、利用者が次の行動を決められる | [知ることで達成](../../internal/knowledge/examples/write-use-case/read-to-decide.md) |
| 購買申請の承認 | 承認の決着を待つ相手が期限で変わり、承認結果の確認で目的を果たす | [期限をまたいで結果を待つ](../../internal/knowledge/examples/write-use-case/waiting-through-deadline.md) |
| 研究助成の選考 | 判断する人と結果を使う人が異なり、後者が結果と理由を受け取って目的を果たす | [相手が結果を受け取って達成](../../internal/knowledge/examples/write-use-case/result-received-by-applicant.md) |
| 倉庫の出荷と集荷 | 結果が分かった明細から次に進めるが、全件の確認には残りの結果も要る | [一部の成立で先に進む](../../internal/knowledge/examples/write-use-case/partial-fulfillment.md) |
| 倉庫の出荷と集荷 | 送信前の停止や応答消失の後、確定済みの明細の結果を元の番号で問い合わせる | [結果不明からの確認](../../internal/knowledge/examples/write-use-case/unknown-result.md) |
| 講座の予約 | 対象を選んでから拒まれ、分かった理由に応じて別の対象に申し込める | [拒否後に対象を選び直す](../../internal/knowledge/examples/write-use-case/retry-after-refusal.md) |
| 申込フォームの定義 | 中断後も開始時の版と次の設問を確認できれば、同じ回答を続けられる | [中断前の版で再開](../../internal/knowledge/examples/write-use-case/resume-on-original-version.md) |

## 完了条件

保存先の絶対パスを `python3 scripts/use_case.py check` に渡し、BDD の番号と構造、リンクで指定した BDD の ID を検査する。

目的と達成条件が対応し、すべての場面から観測できる結果を読めることを確かめる。関連資料がある場合は、各場面に必要な操作と観測の根拠を照合する。

[同じ一件で保証と次の判断の前提を照合する](../../internal/knowledge/SKILL.md#同じ一件で保証と次の判断の前提を照合する)。資料が[検証を指さない](../../internal/knowledge/SKILL.md#資料から検証を指さない)ことを確かめ、改訂結果は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って報告する。
