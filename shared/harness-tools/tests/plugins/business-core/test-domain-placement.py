#!/usr/bin/env python3
"""業務の約束、業務知識、永続化が、業務領域のディレクトリに置かれているかの検査を確かめる。"""

import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from validation_cases import staged  # noqa: E402

PACKAGE = Path(__file__).resolve().parents[5] / "plugins/product-development/business-core"
EXAMPLES = staged("business-core")
CHECKS = {
    "業務の約束": PACKAGE / "skills/formulate-business-promise/scripts/business_promise.py",
    "業務知識": PACKAGE / "skills/formulate-business-knowledge/scripts/business_knowledge.py",
    "永続化": PACKAGE / "skills/formulate-persistence/scripts/immutable_model.py",
}
PROMISE_LINK = re.compile(r"\]\(([^/()]+の業務の約束\.md)")
OUTSIDE = "業務領域のディレクトリの外にある"


class DomainPlacementTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve() / "examples"
        shutil.copytree(EXAMPLES, self.root)
        self.documents = [(kind, path) for kind in CHECKS for path in sorted(self.root.rglob(f"*の{kind}.md"))]
        self.assertEqual({kind for kind, _ in self.documents}, set(CHECKS))

    def expect(self, kind, path, status, message=""):
        result = subprocess.run([sys.executable, "-I", str(CHECKS[kind]), "check", str(path)], capture_output=True, text=True)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, status, output)
        self.assertIn(message, output)

    def outside(self, path):
        """同じ事業の、業務領域のディレクトリの外の置き場。"""
        place = path.parents[2] / "業務連携"
        place.mkdir(exist_ok=True)
        return place / path.name

    def test_every_example_is_accepted_in_its_domain(self):
        for kind, path in self.documents:
            with self.subTest(path.name):
                self.assertEqual(path.parent.parent.name, "業務領域")
                self.expect(kind, path, 0)

    def test_document_outside_a_domain_is_rejected(self):
        for kind, path in self.documents:
            with self.subTest(path.name):
                moved = self.outside(path)
                path.rename(moved)
                self.expect(kind, moved, 1, OUTSIDE)
                moved.rename(path)

    def test_declaration_in_the_body_is_rejected(self):
        for kind, path in self.documents:
            with self.subTest(path.name):
                text = path.read_text(encoding="utf-8")
                for place in (path, self.outside(path)):
                    place.write_text(f"業務領域ID: `ROOM-ENTRY`\n\n{text}", encoding="utf-8")
                    self.expect(kind, place, 1, "業務領域ID を資料の本文に宣言している")
                path.write_text(text, encoding="utf-8")

    def test_missing_or_ambiguous_readme_is_rejected(self):
        for kind, path in self.documents:
            readme = path.parent / "README.md"
            text = readme.read_text(encoding="utf-8")
            for body, message in (
                ("# 業務領域\n", OUTSIDE),
                (f"<!--\n{text}\n-->\n", OUTSIDE),
                (text + "業務領域ID: `OTHER`\n", "食い違っている"),
            ):
                with self.subTest(path.name, message=message):
                    readme.write_text(body, encoding="utf-8")
                    self.expect(kind, path, 1, message)
            readme.write_text(text, encoding="utf-8")

    def test_knowledge_pointing_to_a_promise_in_another_domain_is_rejected(self):
        paired = set()
        for path in sorted(self.root.rglob("*の業務知識.md")):
            text = path.read_text(encoding="utf-8")
            names = set(PROMISE_LINK.findall(text))
            self.assertEqual(len(names), 1, path)
            promise = path.parent / names.pop()
            paired.add(promise)
            with self.subTest(path.name):
                neighbor = path.parents[1] / "別の業務領域"
                neighbor.mkdir(exist_ok=True)
                (neighbor / "README.md").write_text("業務領域ID: `ROOM-ENTRY`\n", encoding="utf-8")
                other = neighbor / promise.name
                promise.rename(other)
                path.write_text(text.replace(f"]({promise.name}", f"](../別の業務領域/{promise.name}"), encoding="utf-8")
                self.expect("業務知識", path, 1, "業務の約束と業務領域ID が一致しない")
                other.rename(promise)
                path.write_text(text, encoding="utf-8")
        self.assertEqual(paired, set(self.root.rglob("*の業務の約束.md")))

    def test_unreadable_document(self):
        self.expect("業務の約束", self.root / "missing.md", 2)


if __name__ == "__main__":
    unittest.main()
