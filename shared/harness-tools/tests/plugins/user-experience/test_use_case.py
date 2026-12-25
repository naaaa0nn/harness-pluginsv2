"""ユースケースの検査入口と同梱見本を確かめる。"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


PACKAGE = Path(__file__).resolve().parents[5] / "plugins/user-experience"
SKILL = PACKAGE / "skills/formulate-use-case"
EXAMPLES = PACKAGE / "skills/formulate-use-case/assets/examples"
CHECKER = SKILL / "scripts/use_case.py"


CASE = """\
業務領域ID: `ROOM-RESERVATION`

### [BDD-ROOM-RESERVATION-001] 集合場所を確認する

```gherkin
Given: 木村は参加する回を選んだ
When: 木村はその回の案内を確認する
Then: 木村は集合場所が分かる
```
"""


def check(path):
    return subprocess.run(
        [sys.executable, str(CHECKER), "check", str(path)],
        capture_output=True,
        text=True,
    )


class UseCaseTest(unittest.TestCase):
    def test_all_bundled_examples(self):
        examples = sorted(EXAMPLES.rglob("*.md"))
        self.assertTrue(examples, "同梱見本が無い")
        for example in examples:
            with self.subTest(example=example):
                result = check(example)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_bdd_format(self):
        accepted = {
            "本文と場面名の言い換え": "# 当日の案内を読む\n\n" + CASE.replace(
                "集合場所を確認する", "どこに集まるかが分かる"
            ),
            "改訂で欠番になった番号は振り直さない": CASE.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-009"),
        }
        rejected = {
            "桁の違う重複": (CASE + "\n" + CASE.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-0001"), "重複"),
            "3桁未満": (CASE.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-01"), "3桁"),
            "番号0": (CASE.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-000"), "番号が 0"),
            "業務領域の無い旧い形": (CASE.replace("BDD-ROOM-RESERVATION-001", "BDD-UJ-001"), "持っていない"),
            "宣言と違う業務領域": (CASE.replace("BDD-ROOM-RESERVATION-001", "BDD-SHOP-001"), "一致しない"),
            "宣言が無い": (CASE.replace("業務領域ID: `ROOM-RESERVATION`", ""), "宣言が無い"),
            "種別の入った形": (CASE.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-UJ-001"), "持っていない"),
            "見出しのない Gherkin": (CASE.replace("### [BDD-ROOM-RESERVATION-001] 集合場所を確認する", ""), "対応する"),
            "空の When": (CASE.replace("When: 木村はその回の案内を確認する", "When:"), "内容を伴う一行"),
            "When と Then の逆転": (
                CASE.replace("When: 木村はその回の案内を確認する", "Then: 木村は案内を読む")
                .replace("Then: 木村は集合場所が分かる", "When: 木村は案内を確認する"),
                "この順に",
            ),
        }
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "use-case.md"
            for name, body in accepted.items():
                with self.subTest(name=name):
                    path.write_text(body, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 0, result.stderr)
            for name, (body, diagnostic) in rejected.items():
                with self.subTest(name=name):
                    path.write_text(body, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1, result.stderr)
                    self.assertIn(diagnostic, result.stderr)

    def test_sequence_diagram(self):
        figure = """
```mermaid
sequenceDiagram
    actor K as 木村
    participant S as 案内
    K->>S: 選んだ回の案内を確認する
    S--xK: 集合場所
    S-->>K: 集合場所
    Note over K,S: BDD-ROOM-RESERVATION-001
```
"""
        cases = {
            "場面とそろう": (figure, None),
            "宣言の無い相手": (figure.replace("S--xK", "T--xK"), "宣言されていない"),
            "この資料に無い場面": (figure.replace("RESERVATION-001", "RESERVATION-002"), "場面に無い"),
            "場面を指さない": (figure.replace("BDD-ROOM-RESERVATION-001", "完了"), "ID が無い"),
            "やりとりしない人": (figure.replace("    K->>S", "    actor X as 係員\n    K->>S"), "やりとりしていない"),
        }
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "use-case.md"
            for name, (body, diagnostic) in cases.items():
                with self.subTest(name=name):
                    path.write_text(CASE + body, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1 if diagnostic else 0, result.stderr)
                    self.assertIn(diagnostic or "", result.stderr)

    def test_bdd_reference(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "use-case.md"
            source = path.with_name("upstream.md")
            source.write_text("## [BDD-ROOM-RESERVATION-012] 参照先\n", encoding="utf-8")
            path.write_text(CASE + "\n[BDD-ROOM-RESERVATION-0012](upstream.md)\n", encoding="utf-8")
            result = check(path)
            self.assertEqual(result.returncode, 0, result.stderr)

            for link, diagnostic in [
                ("[BDD-ROOM-RESERVATION-999](upstream.md)", "0件"),
                ("[BDD-ROOM-RESERVATION-012](missing.md)", "参照先を読めない"),
            ]:
                with self.subTest(link=link):
                    path.write_text(CASE + f"\n{link}\n", encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1, result.stderr)
                    self.assertIn(diagnostic, result.stderr)


if __name__ == "__main__":
    unittest.main()
