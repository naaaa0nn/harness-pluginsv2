#!/usr/bin/env python3
"""ユースケースの検査が節の抜けを落とすことと、ひな形がどの見本にもある固定の行を持つことを確かめる。"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
sys.path.insert(0, str(ROOT / "shared/harness-tools/tests"))
from section_checks import SectionChecks, SharedRowChecks, section_problems, templates  # noqa: E402
from validation_cases import staged  # noqa: E402

PACKAGE = ROOT / "plugins/product-development/user-experience"
USE_CASE = PACKAGE / "skills/formulate-use-case"
EXPERIENCE = staged("user-experience")


class SectionsTest(SectionChecks, SharedRowChecks, unittest.TestCase):
    kinds = {
        "ユースケース": (USE_CASE / "scripts/use_case.py", "user-journey-bdd.md", EXPERIENCE / "経費精算/ユースケース/立て替えたお金を返してもらうのユースケース.md"),
    }
    worked = {
        kind: (PACKAGE / "skills" / template, sorted(EXPERIENCE.glob(f"*/{kind}/*.md")))
        for kind, template in {
            "ユースケース": "formulate-use-case/assets/templates/user-journey-bdd.md",
            "動線": "formulate-user-flow/assets/templates/user-flow.md",
            "画面": "formulate-wireframe/assets/templates/wireframe.md",
        }.items()
    }
    examples = EXPERIENCE

    def test_commented_or_quoted_section_does_not_count(self):
        checker, _, example = self.kinds["ユースケース"]
        text = example.read_text(encoding="utf-8")
        for wrap in ("<!--\n## 未達と回復\n-->", "```text\n## 未達と回復\n```"):
            with self.subTest(wrap):
                problems = [issue for _, issue in section_problems(templates(checker), text.replace("## 未達と回復", wrap))]
                self.assertTrue(any("「## 未達と回復」の節が無い" in issue for issue in problems), problems)


if __name__ == "__main__":
    unittest.main()
