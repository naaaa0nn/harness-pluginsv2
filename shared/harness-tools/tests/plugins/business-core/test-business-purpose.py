#!/usr/bin/env python3
"""業務の目的の検査が、表題の下の説明の抜けを見つけ、追加の節の有無では落とさないことを確かめる。

固定の節の抜けは test-sections.py、置き場と業務領域ID は test-domain-placement.py が確かめる。
"""

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

CHECK = Path(__file__).resolve().parents[5] / "plugins/business-core/skills/formulate-business-purpose/scripts/business_purpose.py"
FIXTURE = Path(__file__).resolve().parent / "fixtures/section-checks/packing"


class BusinessPurposeTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.path = Path(work.name) / "packing/business-purpose.md"
        shutil.copytree(FIXTURE, self.path.parent)
        self.text = self.path.read_text(encoding="utf-8")
        self.title, rest = self.text.split("\n", 1)
        self.introduction, sections = rest.split("\n## ", 1)
        self.sections = "\n## " + sections

    def expect(self, text, status, message=""):
        self.path.write_text(text, encoding="utf-8")
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(self.path)], capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def test_document_without_additional_sections_is_accepted(self):
        self.expect(self.text, 0)

    def test_additional_section_is_accepted(self):
        self.expect(self.text + "\n## それでも防げないこと\n\n運ぶ途中で箱が破れることは防げない。\n", 0)

    def test_missing_introduction_is_rejected(self):
        for body in ("\n", "\n<!-- だれが何をできるようになるか -->\n"):
            with self.subTest(body):
                self.expect(self.title + "\n" + body + self.sections, 1, "だれが何をできるようになる業務かの説明が無い")

    def test_missing_or_repeated_title_is_rejected(self):
        self.expect(self.introduction + self.sections, 1, "表題")
        self.expect(self.text + "\n# 別の業務の目的\n\n説明。\n", 1, "2 個ある")


if __name__ == "__main__":
    unittest.main()
