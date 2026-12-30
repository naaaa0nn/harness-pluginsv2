"""検査に合格する小さな一式。テストは、ここから一か所だけを壊して使う。"""

import subprocess
import sys
from html import escape
from pathlib import Path

PLUGIN = Path(__file__).resolve().parents[5] / "plugins/product-development/technical-design"
FEATURE_CHECK = PLUGIN / "skills/formulate-feature-design/scripts/feature_design.py"
SYSTEM_CHECK = PLUGIN / "skills/formulate-system-design/scripts/system_design.py"
FORMAL_CHECK = PLUGIN / "skills/formulate-formal-verification/scripts/formal_verification.py"

CELLS = '<mxCell id="0"/><mxCell id="1" parent="0"/><mxCell id="2" value="予約" vertex="1" parent="1"/>'


def svg(page):
    return f'<svg xmlns="http://www.w3.org/2000/svg" content="{escape(f"<mxfile><diagram>{page}</diagram></mxfile>")}"/>'


def model(cells):
    return f"<mxGraphModel><root>{cells}</root></mxGraphModel>"


FEATURE = """\
# 通知

最優先は、予約の成立を知らせ損ねないことだ。そのために、二通届くことは許す。通知は予約と別に確定し、届くまで送り直す。

## 約束すること

- 予約の成立から1時間以内に、メール配信へ渡す。途中で失敗しても、期限までに直せばよい。

## 送り直す

[全体の「予約が成立したら、必ず知らせる」](../全体.md#予約が成立したら必ず知らせる)に従い、記録を残してから送る。

```mermaid
sequenceDiagram
    participant N as 通知
    participant M as 外部のメール配信
    actor E as 予約者
    N->>M: 通知を送る
    M->>E: 一通目
    M--xN: 受け付けたという応答
    N->>M: もう一度送る
```

## 壊れたら、だれに何が起き、だれがどう戻すか

| 起きること | 困る人と、困り方 | 気づき方と、かかる時間 | 戻す人と、戻し方 | 確かめ方 |
|---|---|---|---|---|
| 応答を失い、もう一度送る | 予約者に二通届く | 気づかない | 戻せない。二通目は無視してもらう | [記録の「応答を失う」](../形式検証/検証の記録.md#応答を失う) |
| 送る前に止まる | 予約者が成立を知らない | 予約と送信の記録を比べ、10分で気づく | 通知が、残った記録から送り直す | 確かめていない。公開の前に、担当が処理を止めて試す |
| 配信の会社が一日止まる | 予約者が成立を知らない | 渡せない件数で、10分で気づく | 担当が、窓口で知らせる | 確かめていない。店長が、その日の知らせを引き受けた |

## どう確かめたか

- **確かめた**：応答を失う順序を試した。

## まだ決まっていないこと

該当なし。値はすべて決まっている。
"""

SYSTEM = """\
# 全体

最優先は、二重に予約しないことだ。そのために、確かめられない間は受け付けない。

## 機能の一覧

| 機能 | 最優先すること | 譲ること |
|---|---|---|
| [通知](機能/通知.md) | 知らせ損ねない | 二通届く |

## 機能をまたぐ約束

### 予約が成立したら、必ず知らせる

予約が確定した直後に止まると、だれも知らせない。

- **通知**：[残った記録から送り直す](機能/通知.md#送り直す)。

## 部品と、分けた理由

| 部品 | 決めること | 持つデータ | 頼る相手 |
|---|---|---|---|
| 予約 | 予約の成否 | 予約 | 通知 |
| 通知 | だれへ送るか | 送信の記録 | 外部のメール配信 |

## 構成

![予約と通知を一つの区画に置く](全体.assets/構成図.drawio.svg)

## 権限

- 予約だけが、予約の記録に書く。

## 全体が止まったとき

| 起きること | 困る人と、困り方 | 気づき方と、かかる時間 | 戻す人と、戻し方 | 確かめ方 |
|---|---|---|---|---|
| データベースが止まる | 予約者が予約できない | 外からの試行で、1分で気づく | 待機系へ自動で切り替わる | [下の「どう確かめたか」](#どう確かめたか) |

## 記録を失ったとき

該当なし。この題材では扱わない。

## 費用

| 項目 | 数量の式 | 月額 |
|---|---|---|
| 共通 | 一台 | 未見積もり |

## どう確かめたか

- **これから確かめる**：公開の前に切り替える。

## まだ決まっていないこと

- 月額の上限。店長が決める。
"""

TEXT = """# 予約の形式検証

応答を失っても、二重に予約しないかを、コンピューターで全部試した。

**識別子を付ければ、試した範囲では、二重にならなかった。**

## 未決事項

1. この設計を採るか。

## 決まりと理由

### 頼みごとに識別子を付ける

**変えると**：応答を失い、送り直した予約が二件になる。

**検証範囲**：申込者1人、送り直し2回。（[記録](検証の記録.md#応答を失う)）

## 残存リスク

該当なし。試した失敗は、どれも識別子が防ぐ。

## 事前の確認事項

該当なし。実物に頼る前提が無い。

## 対象外

- **待ち時間。** 負荷をかけて測る。

確かめ直す時は、[検証の記録](検証の記録.md)を使う。
"""

NOTICE = "[通知の壊れ方](../機能/通知.md#壊れたらだれに何が起きだれがどう戻すか)"
WHOLE = "[全体が止まったとき](../全体.md#全体が止まったとき)"
RECORD = f"""# 予約の検証の記録

**条件**：1件。見つかった1件、ほかの条件か前提が防ぐ0件、未確認0件。

## 応答を失う

- **確かめる決まり**：{NOTICE}の、応答を失う時
- **検証する根拠**：席が無い人が来場する。
- **違反とみなすこと**：一人に二件の予約がある（`onlyOne`）。
- **道具と、選んだ理由**：Quint。送り直す順序で結果が変わる。
- **試す範囲**：申込者1人、送り直し2回。
- **モデル**：`再送.qnt`
- **正常に終わった例**：`bookedTest`。
- **違反が起こりうる場面に届いた例**：`lostTest`。
- **資料の例と同じ答えか**：応答喪失の例は `lostTest` で一致した。
- **前提に置いたこと**：無い。
- **省いたこと**：料金。件数に関わらない。

```sh
quint verify "再送.qnt" --invariants onlyOne
```

| 条件 | 外したモデル | 落ちた性質 | 外すと起きたこと | 結果 |
|---|---|---|---|---|
| 識別子を付ける | `noKey` | `onlyOne` | 送り直した予約が二件になった | 見つかった |

## 未検証の範囲

| 確かめていないこと | 対象の決まり | 確かめない根拠 | 分からないまま残ること |
|---|---|---|---|
| 途中で止まること | {WHOLE} | 一つのトランザクションで確定する | 無い |
"""
QUINT = "run bookedTest = init\nrun lostTest = init\nval onlyOne = true\naction noKey = step\n"

FILES = {
    "全体.md": SYSTEM,
    "機能/通知.md": FEATURE,
    "全体.assets/構成図.drawio.svg": svg(model(CELLS)),
    "形式検証/検証の記録.md": RECORD,
    "形式検証/予約の形式検証.md": TEXT,
    "形式検証/再送.qnt": QUINT,
}


def write(root, files=FILES):
    for name, text in files.items():
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")


def changed(text, old, new):
    """正例の一か所だけを変える。変える所が一つに決まらなければ、壊れていない資料を試さないように止める。"""
    if text.count(old) != 1:
        raise AssertionError(f"変える所が一つに決まらない: {old}")
    return text.replace(old, new)


def run(checker, *arguments):
    return subprocess.run([sys.executable, "-I", str(checker), *map(str, arguments)], capture_output=True, text=True)


def messages(result):
    """診断の文だけを返す。"""
    return [line.split(": ", 1)[1] for line in result.stderr.splitlines()]
