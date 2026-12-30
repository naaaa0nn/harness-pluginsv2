#!/usr/bin/env python3
"""ひな形の必須の節を一つずつ消した資料を、業務コアの五つの検査が落とすことを確かめる。"""

import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
sys.path.insert(0, str(ROOT / "shared/harness-tools/tests"))
from section_checks import SectionChecks, SharedRowChecks, section_problems, templates, without  # noqa: E402
from validation_cases import staged  # noqa: E402

CORE = ROOT / "plugins/product-development/business-core/skills"
WORKED = staged("business-core")
DOMAINS = WORKED / "電子チケット/業務領域"
FIXTURES = Path(__file__).resolve().parent / "fixtures/section-checks"
# 名前: (検査, 当てるひな形, 見本)
KINDS = {
    "業務の約束": (CORE / "formulate-business-promise/scripts/business_promise.py", "business-promise.md", FIXTURES / "packing/business-promise.md"),
    "業務知識": (CORE / "formulate-business-knowledge/scripts/business_knowledge.py", "business-knowledge.md", FIXTURES / "packing/business-knowledge.md"),
    "業務連携": (CORE / "formulate-business-collaboration/scripts/business_collaboration.py", "business-collaboration.md", WORKED / "電子チケット/業務連携/開催の中止の業務連携.md"),
    "永続化": (CORE / "formulate-persistence/scripts/immutable_model.py", "command-data-model.md", WORKED / "経費精算/業務領域/2_立替の返済/立替の返済の永続化.md"),
}

EXAMPLES = {
    "業務の約束": sorted(WORKED.glob("*/業務領域/*/*業務の約束.md")),
    "業務知識": sorted(WORKED.glob("*/業務領域/*/*業務知識.md")),
    "業務連携": sorted(WORKED.glob("*/業務連携/*の業務連携.md")),
    "永続化": sorted(WORKED.glob("*/業務領域/*/*永続化.md")),
}


class SectionsTest(SectionChecks, SharedRowChecks, unittest.TestCase):
    worked = {kind: (KINDS[kind][0].parents[1] / "assets/templates" / KINDS[kind][1], paths) for kind, paths in EXAMPLES.items()}

    @classmethod
    def setUpClass(cls):
        work = tempfile.TemporaryDirectory()
        cls.addClassCleanup(work.cleanup)
        cls.examples = Path(work.name) / "examples"
        shutil.copytree(WORKED, cls.examples)
        staged_fixtures = cls.examples / "section-checks"
        shutil.copytree(FIXTURES, staged_fixtures)
        cls.kinds = {
            kind: (checker, template,
                   staged_fixtures / path.relative_to(FIXTURES) if path.is_relative_to(FIXTURES)
                   else cls.examples / path.relative_to(WORKED))
            for kind, (checker, template, path) in KINDS.items()
        }

    def test_shared_label_in_the_parent_is_checked(self):
        """制約に共通の条件を親の節に一度だけ書いた資料でも、条件の中の項目が欠ければ落とす。"""
        checker, _, _ = KINDS["永続化"]
        own = (DOMAINS / "3_入場/入場の永続化.md").read_text(encoding="utf-8")
        head, *constraints, rest = re.split(r"(?=^#### 業務制約: |^### 操作の競合)", own, flags=re.MULTILINE)
        parts = [re.split(r"(?=^\*\*満たすべき条件\*\*)", constraint, flags=re.MULTILINE) for constraint in constraints]
        text = head + parts[0][1] + "".join(constraint for constraint, _ in parts) + rest
        self.assertEqual(section_problems(templates(checker), text), [])
        for start in ("- 届く経路：", "- 拒まないこと："):
            with self.subTest(start):
                self.assertTrue(section_problems(templates(checker), without(text, start, body=False)))


if __name__ == "__main__":
    unittest.main()
