"""BDD の ID の一覧コマンドを確かめる。"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from validation_cases import staged  # noqa: E402

ROOT = Path(__file__).resolve().parents[5]
EXAMPLES = staged("business-core")
COMMAND = ROOT / "plugins/product-development/business-core/internal/bdd/scripts/bdd_ids.py"


def run(*args):
    return subprocess.run(
        [sys.executable, "-I", str(COMMAND), *map(str, args)], capture_output=True, text=True,
    )


class BddIdsTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def test_groups_ids_of_several_directories_by_domain(self):
        self.write("docs/shop/README.md", "業務領域ID: `SHOP`\n")
        self.write("docs/shop/rules.md",
                   "## [BDD-SHOP-001] 一\n## [BDD-SHOP-007] 二\n<!-- ## [BDD-SHOP-009] 例 -->\n"
                   "```\n## [BDD-SHOP-008] 例\n```\n")
        self.write("example/other/README.md", "業務領域ID: `SHOP`\n")
        self.write("example/other/queries.md", "### [BDD-SHOP-0001] 重複\n## [BDD-SHOP-BK-001] 種別の入った形\n")
        self.write("tests/a/a_test.txt", '"BDD-SHOP-001" "BDD-SHOP-005" "BDD-BK-001"\n')
        self.write("more/b_test.txt", "BDD-SHOP-SUB-001\n")
        result = run(self.root / "docs", self.root / "example", "--tests", self.root / "tests",
                     "--tests", self.root / "more")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("資料の BDD 2 / 重複 1 / 宣言の重なり 1 / 形が違う見出し 1 / "
                      "テストが名乗っていない BDD 1 / 資料に無い ID の名乗り 3", result.stdout)
        self.assertIn("ID の数 2 / 最大の番号 007", result.stdout)
        for line in ("## SHOP\n", "- BDD-SHOP-007 ", "- BDD-SHOP-005 ", "- BDD-BK-001 ", "- BDD-SHOP-SUB-001 "):
            self.assertIn(line, result.stdout)

    def test_use_case_name_overlaps_are_listed(self):
        self.write("docs/shop/README.md", "業務領域ID: `SHOP`\n")
        self.write("docs/shop/rules.md", "## [BDD-SHOP-001] 一\n")
        self.write("docs/cases/a.md", "ユースケースID: `BUY`\n### [BDD-BUY-001] 一\n")
        self.assertIn("宣言の重なり 0", run(self.root / "docs").stdout)
        self.write("docs/cases/b.md", "ユースケースID: `BUY`\n### [BDD-BUY-002] 二\n")
        self.write("docs/cases/c.md", "ユースケースID: `SHOP`\n### [BDD-SHOP-002] 三\n")
        self.assertIn("重複 0 / 宣言の重なり 2", run(self.root / "docs").stdout)

    def test_word_without_declaration_is_listed(self):
        self.write("docs/shop/README.md", "業務領域ID: `SHOP`\n")
        self.write("docs/shop/rules.md", "## [BDD-SHOP-001] 一\n## [BDD-SHOP-UJ-001] 種別の入った形\n")
        result = run(self.root / "docs")
        self.assertIn("形が違う見出し 1", result.stdout)
        self.assertIn("- BDD-SHOP-UJ-001 ", result.stdout)

    def test_without_tests_reports_only_documents(self):
        self.write("docs/README.md", "業務領域ID: `SHOP`\n")
        self.write("docs/a.md", "## [BDD-SHOP-001] 一\n")
        result = run(self.root / "docs", self.root / "docs")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("重複 0", result.stdout)
        self.assertNotIn("名乗", result.stdout)

    def test_bundled_examples_have_unique_ids(self):
        result = run(EXAMPLES)
        self.assertIn("重複 0 / 宣言の重なり 0 / 形が違う見出し 0", result.stdout, result.stderr)

    def test_missing_input(self):
        (self.root / "docs").mkdir()
        self.assertEqual(run(self.root / "docs").returncode, 2)
        self.assertEqual(run(self.root / "none").returncode, 2)


if __name__ == "__main__":
    unittest.main()
