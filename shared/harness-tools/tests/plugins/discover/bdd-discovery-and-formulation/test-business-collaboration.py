#!/usr/bin/env python3
"""業務連携の検査を、同梱見本全件と読み取りを壊す入力で確かめる。"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[6]
SKILL = ROOT / "plugins/discover/bdd-discovery-and-formulation/skills/write-business-collaboration"
CHECKER = SKILL / "scripts/business_collaboration.py"
SCENARIO = """## [BDD-BC-001] 受付を確かめる

```gherkin
Given: 依頼が届いている
When: 受付を確かめる
Then: 依頼の受付が分かる
```
"""


def check(path):
    return subprocess.run(
        [sys.executable, str(CHECKER), "check", str(path)], capture_output=True, text=True,
    )


class BusinessCollaborationTest(unittest.TestCase):
    def test_all_bundled_examples(self):
        examples = sorted((SKILL / "assets/examples").rglob("*.md"))
        self.assertTrue(examples, "同梱見本が見つからない")
        for example in examples:
            with self.subTest(example=example):
                result = check(example)
                self.assertEqual(0, result.returncode, result.stderr)

    def test_check_accepts_wording_changes_and_retired_numbers(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "連携.md"
            second = SCENARIO.replace("BDD-BC-001", "BDD-BC-004")
            path.write_text(
                "# 集荷\n\n## 引渡しを確かめる\n\n" + SCENARIO + "\n"
                + second.replace("依頼の受付が分かる", "受付済みと確認できる"),
                encoding="utf-8",
            )
            result = check(path)
            self.assertEqual(0, result.returncode, result.stderr)

    def test_check_rejects_unreadable_scenarios(self):
        cases = [
            (SCENARIO.replace("BDD-BC-001", "BDD-BC-000"), "番号が 0"),
            (SCENARIO.replace("BDD-BC-001", "BDD-BC-01"), "3桁以上"),
            (SCENARIO + "\n" + SCENARIO.replace("BDD-BC-001", "BDD-BC-0001"), "重複"),
            (SCENARIO.replace("BDD-BC-001", "BDD-BK-001"), "BDD-BC"),
            (SCENARIO.replace("[BDD-BC-001] ", ""), "対応する BDD ID が無い"),
            (SCENARIO.replace("Then:", "When:"), "When が二つ以上"),
            (SCENARIO.replace("Then:", "And:"), "Given、When、Then をこの順に"),
        ]
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "連携.md"
            for source, message in cases:
                with self.subTest(message=message, source=source):
                    path.write_text(source, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(1, result.returncode, result.stderr)
                    self.assertIn(message, result.stderr)

    def test_check_rejects_link_to_missing_id(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            path = root / "連携.md"
            owner = root / "根拠.md"
            owner.write_text(SCENARIO.replace("BDD-BC-001", "BDD-BK-001"), encoding="utf-8")
            path.write_text("[BDD-BK-004](根拠.md)\n\n" + SCENARIO, encoding="utf-8")
            result = check(path)
            self.assertEqual(1, result.returncode, result.stderr)
            self.assertIn("参照した資料に BDD-BK-004 が無い", result.stderr)


if __name__ == "__main__":
    unittest.main()
