"""スキルに置いた書き方の例をすべて、実際の置き場の形にして、資料の検査と BDD の ID の一覧に通す。

例はスキルごとに分かれているので、題材ごとの業務領域と業務連携に集めた複製を、一時ディレクトリに作る。
"""

import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
SKILLS = ROOT / "plugins/product-development/business-core/skills"
BDD_IDS = ROOT / "plugins/product-development/business-core/internal/bdd/scripts/bdd_ids.py"
# スキル: (検査, 例の名前の終わり)
KINDS = {
    "formulate-business-knowledge": ("business_knowledge.py", "の業務知識"),
    "formulate-persistence": ("immutable_model.py", "の永続化"),
    "formulate-business-promise": ("business_promise.py", "の業務の約束"),
    "formulate-business-collaboration": ("business_collaboration.py", "の業務連携"),
}
SKILL_PATH = re.compile(r"\]\((?:\.\./)+formulate-[a-z-]+/assets/examples/")


def run(*args):
    return subprocess.run([sys.executable, "-I", *map(str, args)], capture_output=True, text=True)


class ShortExamplesTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        self.documents = []
        for skill, (checker, kind) in KINDS.items():
            sources = sorted((SKILLS / skill / "assets/examples").iterdir())
            self.assertTrue(sources, f"{skill} に例が無い")
            for source in sources:
                self.assertTrue(source.stem.endswith(kind) and source.suffix == ".md", f"{source} の名前が「…{kind}.md」でない")
                text = source.read_text(encoding="utf-8")
                document = self.place(source.stem.removesuffix(kind), kind, text) / source.name
                document.write_text(SKILL_PATH.sub("](", text), encoding="utf-8")
                self.documents.append((source, SKILLS / skill / "scripts" / checker, document))

    def place(self, subject, kind, text):
        """題材の置き場を作る。業務領域ID は、業務知識の BDD の ID から取る。"""
        folder = self.root / ("業務連携" if kind == "の業務連携" else f"業務領域/{subject}")
        folder.mkdir(parents=True, exist_ok=True)
        if kind == "の業務知識":
            names = set(re.findall(r"^### \[BDD-([A-Z-]+)-[0-9]+\]", text, re.MULTILINE))
            self.assertEqual(len(names), 1, subject)
            (folder / "README.md").write_text(f"# {subject}\n\n業務領域ID: `{names.pop()}`\n", encoding="utf-8")
        return folder

    def test_examples_pass_the_checker_of_their_skill(self):
        for source, checker, document in self.documents:
            with self.subTest(source.name):
                result = run(checker, "check", document)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertNotRegex(result.stdout, r'"unverified": [1-9]')

    def test_broken_example_is_rejected(self):
        """節を一つ消した例と、Then の無い BDD を持つ例を落とす。"""
        for source, checker, document in self.documents:
            text = document.read_text(encoding="utf-8")
            removed = "約束のために手放したもの" if document.stem.endswith("の業務の約束") else "未決事項"
            broken = [text.replace(f"## {removed}\n", "", 1)]
            if "```gherkin" in text:
                broken.append(re.sub(r"^Then: .*\n", "", text, count=1, flags=re.MULTILINE))
            for number, changed in enumerate(broken):
                with self.subTest(source.name, number=number):
                    self.assertNotEqual(changed, text)
                    document.write_text(changed, encoding="utf-8")
                    self.assertEqual(run(checker, "check", document).returncode, 1)
            document.write_text(text, encoding="utf-8")

    def test_bdd_ids_are_unique_across_the_examples(self):
        result = run(BDD_IDS, self.root)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertRegex(result.stdout, r"重複 0 / 宣言の重なり 0 / 形が違う見出し 0")

    def test_every_example_is_offered_by_its_skill(self):
        """読み手が選べない例を残さない。"""
        for source, _, _ in self.documents:
            skill = source.parents[2]
            guides = [skill / "SKILL.md", *sorted((skill / "references").glob("*.md"))]
            offered = sum(guide.read_text(encoding="utf-8").count(f"assets/examples/{source.name})") for guide in guides)
            self.assertEqual(offered, 1, f"{source.name} を案内する所の数")


if __name__ == "__main__":
    unittest.main()
