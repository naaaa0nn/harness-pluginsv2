#!/usr/bin/env python3
"""業務の目的の業務領域ID と、対になる業務知識の ID との一致を確かめる。"""

import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SKILLS = Path(__file__).resolve().parents[5] / "plugins/business-core/skills"
PURPOSE_CHECK = SKILLS / "formulate-business-purpose/scripts/business_purpose.py"
KNOWLEDGE_CHECK = SKILLS / "formulate-business-knowledge/scripts/business_knowledge.py"
PURPOSES = "formulate-business-purpose/assets/examples"
KNOWLEDGE = "formulate-business-knowledge/assets/examples"
DECLARATION = re.compile(r"^業務領域ID: `[A-Z-]+`\n\n", re.MULTILINE)
PURPOSE_LINK = re.compile(r"/([^/()]+の業務の目的\.md)")


def check(script, path):
    result = subprocess.run([sys.executable, "-I", str(script), "check", str(path)], capture_output=True, text=True)
    return result.returncode, result.stdout + result.stderr


class BusinessPurposeTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        for directory in (PURPOSES, KNOWLEDGE):
            shutil.copytree(SKILLS / directory, self.root / directory)
        self.pairs = {}
        for path in sorted((self.root / KNOWLEDGE).glob("*の業務知識.md")):
            names = set(PURPOSE_LINK.findall(path.read_text(encoding="utf-8")))
            self.assertEqual(len(names), 1, path)
            self.pairs[path] = self.root / PURPOSES / names.pop()

    def expect(self, script, path, status, message=""):
        code, output = check(script, path)
        self.assertEqual(code, status, output)
        self.assertIn(message, output)

    def test_every_example_is_paired_and_accepted(self):
        self.assertEqual(set(self.pairs.values()), set((self.root / PURPOSES).glob("*の業務の目的.md")))
        for knowledge, purpose in self.pairs.items():
            with self.subTest(purpose.name):
                self.expect(PURPOSE_CHECK, purpose, 0)
                self.expect(KNOWLEDGE_CHECK, knowledge, 0)

    def test_missing_id_is_rejected_from_both_sides(self):
        for knowledge, purpose in self.pairs.items():
            with self.subTest(purpose.name):
                text, count = DECLARATION.subn("", purpose.read_text(encoding="utf-8"))
                self.assertEqual(count, 1)
                purpose.write_text(text, encoding="utf-8")
                self.expect(PURPOSE_CHECK, purpose, 1, "業務領域ID の宣言が無い")
                self.expect(KNOWLEDGE_CHECK, knowledge, 1, "業務の目的と業務領域ID が一致しない")

    def test_different_id_is_rejected(self):
        for knowledge, purpose in self.pairs.items():
            with self.subTest(purpose.name):
                text, count = DECLARATION.subn("業務領域ID: `OTHER-DOMAIN`\n\n", purpose.read_text(encoding="utf-8"))
                self.assertEqual(count, 1)
                purpose.write_text(text, encoding="utf-8")
                self.expect(KNOWLEDGE_CHECK, knowledge, 1, "業務の目的と業務領域ID が一致しない")

    def test_readme_declaration(self):
        for name, declaration in (("shop", "業務領域ID: `SHOP`\n"), ("none", "")):
            (self.root / name).mkdir()
            (self.root / name / "README.md").write_text(declaration, encoding="utf-8")
            (self.root / name / "purpose.md").write_text("# 業務の目的\n", encoding="utf-8")
        self.expect(PURPOSE_CHECK, self.root / "shop/purpose.md", 0)
        self.expect(PURPOSE_CHECK, self.root / "none/purpose.md", 1, "宣言が無い")
        (self.root / "shop/purpose.md").write_text("業務領域ID: `OTHER`\n", encoding="utf-8")
        self.expect(PURPOSE_CHECK, self.root / "shop/purpose.md", 1, "食い違っている")
        (self.root / "none/purpose.md").write_text("<!-- \n業務領域ID: `SHOP`\n-->\n", encoding="utf-8")
        self.expect(PURPOSE_CHECK, self.root / "none/purpose.md", 1, "宣言が無い")
        self.expect(PURPOSE_CHECK, self.root / "none/missing.md", 2)


if __name__ == "__main__":
    unittest.main()
