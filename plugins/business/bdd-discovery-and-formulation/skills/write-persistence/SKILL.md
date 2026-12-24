---
name: write-persistence
description: コマンドの判定根拠と確定範囲を、変更前後の BDD で確かめられる永続化の資料にする。「決めた保存の形を書いて」「競合や中断でも決めた形で約束を守れるか確かめて」に使う。
---

# コマンド側の永続化を書く

[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って確定した答えと根拠を受け取る。事実の意味や制約は持ち主の資料を参照し、状態不変条件は番号と名前で指す。

## 確定した保存の保証を変更前後で確かめる

コマンドが確定済みの何を読み、何を一緒に確定し、要求した人にどの最小の結果を返すかを[永続化の知識](../../internal/knowledge/SKILL.md#五つの資料の境界)に照らして書く。確定した論理表、キー、関係の多重度で表し、保証に関わる変化を Before と After の行で示す。

重なり（分離性・競合）は、保存の保証の中の「操作が重なったとき」にまとめ、ほかの節に散らさない。書き方は[操作が重なったときを書く](references/operation-overlap.md)に従う。

保存する事実、復元できる時点、制約や確定範囲の不足や食い違いは[共通の記録の読み方](../../internal/knowledge/SKILL.md#記録の読み方)に従って返す。保証を満たす形が導けるか、持ち主の判断が要るかは[判断が切り替わる境界](../../internal/knowledge/SKILL.md#判断が切り替わる境界)を参照する。

## 論理表と BDD の書式

[テンプレート](assets/templates/command-data-model.md)を使う。保存表現は[保存表現を選ぶ](references/storage-representations.md)に従い、業務の有効期間とシステムの記録期間を取り違えない。列の型は使う RDB の型名で書き、NULL を許すかと、取りうる値が限られる列の値をすべて示す。書き方は[列の型、NULL、取りうる値](references/columns.md)に従う。[追記の記法](references/immutable-data-model.md)と[外部処理の BDD](references/technical-process-lifecycle.md)は該当する合意がある場合に使う。

BDD は固定の `## BDD` の節に一件以上置き、ID は `BDD-<業務領域>-<番号>` で、番号は業務領域で使っている最大の次を使う。固定節、採番、図は[共通規約](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。どの場面を書くかは[場面の選び方](../../internal/knowledge/SKILL.md#同梱書式の共通規約)に従う。成立・拒否・境界・中断・再送・重なりは、制約と重なりの表の各行で保存の保証に結果の違いが生じるかを探す観点にし、一件で複数の行の保証を確かめられるなら同じ BDD を指す。

拒むときは理由、保つもの、利用者に示す事実を書き、文面は[公開の契約に任せる](../../internal/knowledge/SKILL.md#拒否の文面は公開の契約が持つ)。ロック、分離レベル、トランザクション、インデックス、型の長さや精度は物理設計が持つので書かず、物理設計への申し送りには守る結果を記す。「版」の意味の語は「バージョン」と書く。

一文ごとに改行し、段落は二、三文、並ぶものは箇条書き、表のセルは短い句にする。図は Markdown 本文の Mermaid で描き、図の前か後に図が示す結論を一文で書く。ER 図は erDiagram で列と関係を省略せずに、何を一緒に確定するかは flowchart で、重なりの進み方は sequenceDiagram で示す。

## 見本

分ける条件が合う見本だけを読み、判断の確かめ方を使う。見本固有の条件や結果は写さない。

| 題材 | 分ける条件 | 見本 |
|---|---|---|
| 図書館の貸出 | 借り直した後も、以前の貸出がいつ終わったかを区別する | [貸出と返却の出来事](assets/examples/event-history.md) |
| 倉庫の出荷と集荷 | 明細確定後に送信前で停止しても、受領後に応答を失っても、未確認の明細と元の番号を保持する | [明細ごとの進捗](assets/examples/batch-progress.md) |
| 講座の予約 | 独立した申込が同じ開催回の残席を取り合う | [集合に対する競合](assets/examples/concurrent-capacity.md) |
| 講座の予約 | 同じ申込を再送するとき、保留などで結果が未確定ならその時点の事実で判定し、確定済みなら元の結果を返す | [確定結果と再送](assets/examples/request-replay.md) |
| 購買申請の承認 | いまの承認段階と期限で次の判定が決まる | [現在の状態](assets/examples/current-approval-state.md) |
| 購買申請の承認 | 受領と、そこから生じる回答期限を一緒に確定する | [事実と義務の確定](assets/examples/procurement-receipt-obligation.md) |
| 申込フォームの定義 | 新しいバージョンが成立しても、回答に使うバージョンの内容を保つ | [確定したバージョン](assets/examples/fixed-version.md) |
| 研究助成の選考 | 委員が選んだ採否と理由が揃って初めて結果を伝えられる | [採否と理由の同時確定](assets/examples/atomic-decision.md) |
| 部署宛てのお知らせ | 同じ対象時点でも、発効日の訂正を把握した時点で答えが変わる | [発効と確定の二つの時点](assets/examples/effective-and-recorded-time.md) |

## 完了条件

保存先の絶対パスを [永続化の検査](scripts/immutable_model.py) の `check` に渡し、論理表、列の型・NULL・取りうる値、ER 図と表の一致、BDD の構造と値、参照の持ち主を検査する。

[同じ一件で保証と次の判断の前提を照合する](../../internal/knowledge/SKILL.md#同じ一件で保証と次の判断の前提を照合する)。資料が[検証を指さない](../../internal/knowledge/SKILL.md#資料から検証を指さない)ことを確かめ、改訂結果は[共通の記録](../../internal/knowledge/SKILL.md#記録の読み方)に従って報告する。
