#!/usr/bin/env python3
"""技術設計のひな形が、どの見本にもある固定の行を持つことを確かめる。"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
sys.path.insert(0, str(ROOT / "shared/harness-tools/tests"))
from section_checks import SharedRowChecks  # noqa: E402
from validation_cases import staged  # noqa: E402

PACKAGE = ROOT / "plugins/product-development/technical-design"
EXAMPLES = staged("technical-design")


class SectionsTest(SharedRowChecks, unittest.TestCase):
    worked = {
        kind: (PACKAGE / "skills" / template, sorted(EXAMPLES.glob(place)))
        for kind, place, template in (
            ("設計パターンの比較", "*/設計パターンの比較.md", "explore-technical-design/assets/templates/design-comparison.md"),
            ("全体の一枚", "*/全体.md", "formulate-system-design/assets/templates/system-design.md"),
            ("機能の一枚", "*/機能/*.md", "formulate-feature-design/assets/templates/feature-design.md"),
        )
    }


if __name__ == "__main__":
    unittest.main()
