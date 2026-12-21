"""ユースケースの検査入口と同梱見本を確かめる。"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


PACKAGE = Path(__file__).resolve().parents[6] / "plugins/discover/bdd-discovery-and-formulation"
SKILL = PACKAGE / "skills/write-use-case"
CHECKER = SKILL / "scripts/use_case.py"
sys.path.insert(0, str(PACKAGE / "internal/knowledge/scripts"))
from bdd_format import bdd_key, document_bdd_counts


CASE = """\
### [BDD-UJ-001] 集合場所を確認する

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
        examples = sorted((SKILL / "assets/examples").rglob("*.md"))
        self.assertTrue(examples, "同梱見本が無い")
        first_number = bdd_key("BDD-UJ-001")
        for example in examples:
            with self.subTest(example=example):
                result = check(example)
                self.assertEqual(result.returncode, 0, result.stderr)
                numbers = document_bdd_counts(example, {})
                self.assertEqual(next(iter(numbers), None), first_number)

    def test_bdd_format(self):
        accepted = {
            "本文と場面名の言い換え": "# 当日の案内を読む\n\n" + CASE.replace(
                "集合場所を確認する", "どこに集まるかが分かる"
            ),
            "改訂で欠番になった番号は振り直さない": CASE.replace("BDD-UJ-001", "BDD-UJ-009"),
        }
        rejected = {
            "桁の違う重複": (CASE + "\n" + CASE.replace("BDD-UJ-001", "BDD-UJ-0001"), "重複"),
            "3桁未満": (CASE.replace("BDD-UJ-001", "BDD-UJ-01"), "3桁"),
            "番号0": (CASE.replace("BDD-UJ-001", "BDD-UJ-000"), "番号が 0"),
            "異なる種別": (CASE.replace("BDD-UJ-001", "BDD-BK-001"), "BDD-UJ"),
            "見出しのない Gherkin": (CASE.replace("### [BDD-UJ-001] 集合場所を確認する", ""), "対応する"),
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

    def test_bdd_reference(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "use-case.md"
            source = path.with_name("upstream.md")
            source.write_text("## [BDD-BK-012] 参照先\n", encoding="utf-8")
            path.write_text(CASE + "\n[BDD-BK-0012](upstream.md)\n", encoding="utf-8")
            result = check(path)
            self.assertEqual(result.returncode, 0, result.stderr)

            for link, diagnostic in [
                ("[BDD-BK-999](upstream.md)", "0件"),
                ("[BDD-BK-012](missing.md)", "参照先を読めない"),
            ]:
                with self.subTest(link=link):
                    path.write_text(CASE + f"\n{link}\n", encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1, result.stderr)
                    self.assertIn(diagnostic, result.stderr)


if __name__ == "__main__":
    unittest.main()
