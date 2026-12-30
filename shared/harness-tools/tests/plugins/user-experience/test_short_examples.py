#!/usr/bin/env python3
"""スキルに置いたユースケース、動線、画面の例を、ひな形の形と、それぞれのスキルの検査に通す。"""

import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[5]
sys.path.insert(0, str(ROOT / "shared/harness-tools/tests"))
from short_examples import ShortExampleChecks  # noqa: E402

PACKAGE = ROOT / "plugins/product-development/user-experience"
SKILLS = PACKAGE / "skills"
USE_CASE = SKILLS / "formulate-use-case/scripts/use_case.py"
FIGURE = PACKAGE / "internal/wireframe-figure/scripts/check-wireframe-doc.py"
BDD_IDS = PACKAGE / "internal/bdd/scripts/bdd_ids.py"
KINDS = {
    "formulate-use-case": ("user-journey-bdd.md", [USE_CASE, "check"], []),
    "formulate-user-flow": ("user-flow.md", [FIGURE], ["--ux"]),
    "formulate-wireframe": ("wireframe.md", [FIGURE], []),
}


def examples(skill):
    return SKILLS / skill / "assets/examples"


def run(*args):
    return subprocess.run([sys.executable, *map(str, args)], capture_output=True, text=True)


class ShortExamplesTest(ShortExampleChecks, unittest.TestCase):
    documents = [
        (example, SKILLS / skill / "assets/templates" / template, SKILLS / skill / "SKILL.md")
        for skill, (template, *_) in KINDS.items()
        for example in sorted(examples(skill).glob("*.md"))
    ]

    def test_examples_pass_the_checker_of_their_skill(self):
        for skill, (_, checker, options) in KINDS.items():
            found = sorted(examples(skill).glob("*.md"))
            self.assertTrue(found, f"{skill} に例が無い")
            for example in found:
                with self.subTest(example.name):
                    result = run(*checker, example, *options)
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_names_and_bdd_ids_are_unique(self):
        directory = examples("formulate-use-case")
        names = run(USE_CASE, "check-names", directory)
        self.assertEqual(names.returncode, 0, names.stdout + names.stderr)
        self.assertRegex(run(BDD_IDS, directory).stdout, r"重複 0 / 宣言の重なり 0 / 形が違う見出し 0")

    def test_every_state_has_its_own_small_figure(self):
        """状態ごとに図があり、使わない図が無く、読む量を増やすほど大きくない。"""
        used = []
        for example in sorted(examples("formulate-wireframe").glob("*.md")):
            text = example.read_text(encoding="utf-8")
            states = re.split(r"^## ", text, flags=re.MULTILINE)
            body = next(part for part in states if part.startswith("状態ごとの画面"))
            for state in re.split(r"^### ", body, flags=re.MULTILINE)[1:]:
                figures = re.findall(r"!\[[^\]]+\]\((図/[^)]+)\)", state)
                with self.subTest(example=example.name, state=state.splitlines()[0]):
                    self.assertEqual(len(figures), 1)
                used += figures
        placed = {f"図/{path.name}": path for path in examples("formulate-wireframe").glob("図/*")}
        self.assertEqual(sorted(used), sorted(placed))
        for path in placed.values():
            self.assertLess(path.stat().st_size, 25_000, path.name)


if __name__ == "__main__":
    unittest.main()
