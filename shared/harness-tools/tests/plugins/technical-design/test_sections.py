#!/usr/bin/env python3
"""技術設計のひな形が、どの見本にもある固定の行を持つことを確かめる。"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
sys.path.insert(0, str(ROOT / "shared/harness-tools/tests"))
from section_checks import SharedRowChecks  # noqa: E402

PACKAGE = ROOT / "plugins/technical-design"
EXAMPLES = PACKAGE / "internal/worked-examples/examples"


class SectionsTest(SharedRowChecks, unittest.TestCase):
    worked = {
        kind: (PACKAGE / "skills" / template, sorted(EXAMPLES.glob(f"*/{kind}.md")))
        for kind, template in {
            "設計パターンの比較": "explore-technical-design/assets/templates/design-comparison.md",
            "非機能要件": "formulate-non-functional-requirements/assets/templates/non-functional-requirements.md",
            "ソフトウェアアーキテクチャ": "formulate-software-architecture/assets/templates/software-architecture.md",
            "クラウドの構成": "formulate-cloud-architecture/assets/templates/cloud-architecture.md",
        }.items()
    }


if __name__ == "__main__":
    unittest.main()
