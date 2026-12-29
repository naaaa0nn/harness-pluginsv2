"""スキルに置いた書き方の例を、業務領域のディレクトリに置いた形で、資料の検査と BDD の ID の一覧に通す。

例はスキルごとに分かれているので、一つの業務領域に集めた複製を一時ディレクトリに作る。
"""

import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
SKILLS = ROOT / "plugins/business-core/skills"
BDD_IDS = ROOT / "plugins/business-core/internal/bdd/scripts/bdd_ids.py"
CHECKERS = {
    "formulate-business-knowledge": "business_knowledge.py",
    "formulate-persistence": "immutable_model.py",
}
SKILL_PATH = re.compile(r"\]\((?:\.\./)+formulate-[a-z-]+/assets/examples/")


def run(*args):
    return subprocess.run([sys.executable, "-I", *map(str, args)], capture_output=True, text=True)


class ShortExamplesTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.domain = Path(work.name).resolve() / "業務領域/1_荷物の預かり"
        self.domain.mkdir(parents=True)
        (self.domain / "README.md").write_text("# 荷物の預かり\n\n業務領域ID: `LUGGAGE`\n", encoding="utf-8")
        self.documents = []
        for skill, checker in CHECKERS.items():
            sources = sorted((SKILLS / skill / "assets/examples").glob("*.md"))
            self.assertTrue(sources, f"{skill} に例が無い")
            for source in sources:
                document = self.domain / source.name
                document.write_text(SKILL_PATH.sub("](", source.read_text(encoding="utf-8")), encoding="utf-8")
                self.documents.append((SKILLS / skill / "scripts" / checker, document))

    def test_examples_pass_the_checker_of_their_skill(self):
        for checker, document in self.documents:
            with self.subTest(document.name):
                result = run(checker, "check", document)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn('"unverified": 0', result.stdout)

    def test_broken_example_is_rejected(self):
        """節を消した例と、Then の無い BDD を持つ例を落とす。"""
        for checker, document in self.documents:
            text = document.read_text(encoding="utf-8")
            for broken in (text.replace("## 未決事項\n", "", 1), re.sub(r"^Then: .*\n", "", text, count=1, flags=re.MULTILINE)):
                with self.subTest(document.name):
                    self.assertNotEqual(broken, text)
                    document.write_text(broken, encoding="utf-8")
                    self.assertEqual(run(checker, "check", document).returncode, 1)
            document.write_text(text, encoding="utf-8")

    def test_bdd_ids_are_unique_across_the_examples(self):
        result = run(BDD_IDS, self.domain)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertRegex(result.stdout, r"重複 0 / 宣言の重なり 0 / 形が違う見出し 0")


if __name__ == "__main__":
    unittest.main()
