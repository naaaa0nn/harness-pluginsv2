"""ソフトウェアアーキテクチャの資料の検査が、正しい資料を通し、一か所だけ壊した資料をその所で落とすことを確かめる。"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


SKILL = Path(__file__).resolve().parents[5] / "plugins/technical-design/skills/formulate-software-architecture"
CHECKER = SKILL / "scripts/software_architecture.py"
EXAMPLES = SKILL.parents[1] / "internal/worked-examples/examples"


DOCUMENT = """\
# 予約の通知のソフトウェアアーキテクチャ

## コンポーネント

| コンポーネント | 判断すること | 持つデータ | 知っている相手 |
|---|---|---|---|
| `予約` | 予約の成否 | 予約 | `通知` |
| `通知` | 誰へ送るか | 送信結果 | 外部のメール配信 |

## 受け渡し

| 元 | 先 | 渡し方 | 起きうる並び | 何が保証するか |
|---|---|---|---|---|
| `予約` | `通知` | 非同期で送る | 二回届く | 起きうるものとして扱う |
| `通知` | 外部のメール配信 | 非同期で送る | 二回届く | 起きうるものとして扱う |

## 壊れ方

| 壊れる場面 | 観測できること | 取り返せること | 取り返せないこと |
|---|---|---|---|
| `FAIL-1` 応答を失い、再送した | 二通届く | 無視できる | 無い |
| `FAIL-2` 通知が失われた | 届かない | 突き合わせれば分かる | 無い |

```mermaid
sequenceDiagram
    participant N as 通知
    participant M as 外部のメール配信
    actor E as 予約者
    N->>M: 通知を送る
    M->>E: 一通目
    M--xN: 受け付けたという応答
    N->>M: もう一度送る
    Note over N,M: FAIL-1
```

## 検知と復旧の手順

| 場面 | どれくらい起きるか | 何で気づくか | 打ち手 | 選び直す件数 |
|---|---|---|---|---|
| `FAIL-1` | 月2通 | — | 防ぐ | — |
| `FAIL-2` | 月1通 | 突き合わせ | 人が判断する | 月3件 |

## 形式検証

```mermaid
stateDiagram-v2
    [*] --> 送信中
```
"""
FAILURE = "| `FAIL-2` 通知が失われた | 届かない | 突き合わせれば分かる | 無い |\n"
RESPONSE = "| `FAIL-2` | 月1通 | 突き合わせ | 人が判断する | 月3件 |\n"
RETRY = "    N->>M: もう一度送る\n"
NOTE = "    Note over N,M: FAIL-1\n"
FIGURE = DOCUMENT[DOCUMENT.index("```mermaid\nsequenceDiagram"):DOCUMENT.index("## 検知と復旧の手順")]


def changed(old, new):
    """正例の一か所だけを変える。変える所が見つからなければ、壊れていない資料を試さないように止める。"""
    if DOCUMENT.count(old) != 1:
        raise AssertionError(f"変える所が一つに決まらない: {old}")
    return DOCUMENT.replace(old, new)


def after(line, added):
    return changed(line, line + added)


ACCEPTED = {
    "正例": DOCUMENT,
    "順番で結果が変わる場面が無く、シーケンス図を置かない": changed(FIGURE, ""),
    "一行の手順が二つの場面を扱う": changed(RESPONSE, "").replace("| `FAIL-1` | 月2通", "| `FAIL-1`、`FAIL-2` | 月3通"),
    "欠番のある番号": DOCUMENT.replace("FAIL-2", "FAIL-7"),
    "受け渡しと逆向きの応答": after(RETRY, "    M-->>N: 受け付けたという応答\n"),
    "人とのやりとりは受け渡しに無くてよい": after(RETRY, "    E->>N: 届いていないと知らせる\n"),
    "一つのコンポーネントの中の処理は受け渡しに無くてよい": after(RETRY, "    N->>N: 送信結果を残す\n"),
    "別名を付けないコンポーネント": DOCUMENT.replace("participant N as 通知", "participant 通知").replace("N->>M", "通知->>M")
    .replace("--xN", "--x通知").replace("over N,", "over 通知,"),
    "コメントの中の書きかけは読まない": after(NOTE + "```\n", "\n<!--\n| `FAIL-9` 書きかけ | | | |\n-->\n"),
}

REJECTED = {
    "場面に番号が無い": (after(FAILURE, "| 応答が返らない | 待つ | やり直せる | 無い |\n"), ["壊れる場面の先頭に FAIL-<番号> が無い"]),
    "場面の番号が重複する": (after(FAILURE, FAILURE.replace("通知が失われた", "予約が落ちた")), [f"FAIL-2 が {DOCUMENT.splitlines().index(FAILURE.strip()) + 1} 行目と重複している"]),
    "場面が手順に無い": (changed(RESPONSE, ""), ["FAIL-2 が「検知と復旧の手順」に無い"]),
    "手順の場面が壊れ方に無い": (after(RESPONSE, RESPONSE.replace("FAIL-2", "FAIL-9")), ["FAIL-9 が「壊れ方」に無い"]),
    "図のコンポーネントがどの表にも無い": (after("    actor E as 予約者\n", "    participant X as 請求\n"), ["請求 が「コンポーネント」にも「受け渡し」にも無い"]),
    "図の相手を宣言していない": (after(RETRY, "    N->>Z: 知らせる\n"), ["Z が actor にも participant にも宣言されていない"]),
    "図のやりとりが受け渡しに無い": (
        after("    actor E as 予約者\n", "    participant R as 予約\n").replace(RETRY, RETRY + "    R->>M: 直接送る\n"),
        ["予約 と 外部のメール配信 のやりとりが「受け渡し」に無い"],
    ),
    "図の番号が壊れ方に無い": (after(NOTE, NOTE.replace("FAIL-1", "FAIL-9")), ["FAIL-9 が「壊れ方」に無い"]),
    "図がどの場面かを示さない": (changed(NOTE, "    Note over N,M: 二通届く\n"), ["シーケンス図に FAIL-<番号> が無い"]),
}


def check(*arguments):
    return subprocess.run([sys.executable, str(CHECKER), *map(str, arguments)], capture_output=True, text=True)


class SoftwareArchitectureTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "software-architecture.md"

    def check(self, text):
        self.path.write_text(text, encoding="utf-8")
        return check(self.path)

    def test_all_bundled_examples(self):
        examples = sorted(EXAMPLES.glob("*/ソフトウェアアーキテクチャ.md"))
        self.assertTrue(examples, "同梱見本が無い")
        for example in examples:
            with self.subTest(example=example):
                result = check(example)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_accepted(self):
        for name, text in ACCEPTED.items():
            with self.subTest(name=name):
                result = self.check(text)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_rejected_only_for_the_broken_part(self):
        for name, (text, expected) in REJECTED.items():
            with self.subTest(name=name):
                result = self.check(text)
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertEqual([line.split(": ", 1)[1] for line in result.stderr.splitlines()], expected)

    def test_diagnostic_points_to_the_line(self):
        text = "<!-- 二行の\nコメント -->\n" + REJECTED["場面に番号が無い"][0]
        result = self.check(text)
        number = text.splitlines().index("| 応答が返らない | 待つ | やり直せる | 無い |") + 1
        self.assertTrue(result.stderr.startswith(f"{self.path}:{number}: "), result.stderr)

    def test_unreadable_input_is_not_a_passed_document(self):
        for name, arguments in {
            "引数が無い": [],
            "相対パス": ["software-architecture.md"],
            "実在しない資料": [self.path.with_name("none.md")],
        }.items():
            with self.subTest(name=name):
                result = check(*arguments)
                self.assertEqual((result.returncode, result.stdout), (2, ""), result.stderr)


if __name__ == "__main__":
    unittest.main()
