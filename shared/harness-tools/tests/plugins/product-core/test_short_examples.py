#!/usr/bin/env python3
"""product-core に置いたコンセプトと何を作るかの例を、ひな形の形に照らす。"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
sys.path.insert(0, str(ROOT / "shared/harness-tools/tests"))
from short_examples import ShortExampleChecks  # noqa: E402

JUDGMENTS = ROOT / "plugins/product-development/product-core/internal/product-judgments"
TEMPLATES = {"のコンセプト.md": "concept.md", "の何を作るか.md": "what-to-build.md"}


class ShortExamplesTest(ShortExampleChecks, unittest.TestCase):
    documents = [
        (example, JUDGMENTS / "assets/templates" / template, JUDGMENTS / "SKILL.md")
        for suffix, template in TEMPLATES.items()
        for example in sorted((JUDGMENTS / "assets/examples").glob(f"*{suffix}"))
    ]

    def test_every_file_is_checked(self):
        self.assertEqual({example for example, *_ in self.documents}, set((JUDGMENTS / "assets/examples").iterdir()))
        self.assertEqual(len(self.documents), len(TEMPLATES))


if __name__ == "__main__":
    unittest.main()
