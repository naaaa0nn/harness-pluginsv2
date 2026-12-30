#!/usr/bin/env python3
"""スキルに置いた書き方の例を、設計の一式の形に集めて、資料の検査に通す。

例はスキルごとに分かれているので、全体の一枚、機能の一枚、案の比較を一時ディレクトリに集め、互いのリンクを一式の中の形に直す。
"""

import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parents[2])]
from design_set import FEATURE_CHECK, PLUGIN, SYSTEM_CHECK, run  # noqa: E402

SKILLS = PLUGIN / "skills"
FEATURE, SYSTEM, COMPARISON = "formulate-feature-design", "formulate-system-design", "explore-technical-design"
LIMIT = 4000


def examples(skill):
    return sorted((SKILLS / skill / "assets/examples").glob("*.md"))


def headings(text):
    """固定の見出し。名前を入れる見出しは、決まった部分だけを返す。"""
    return [line for line in re.sub(r"<!--.*?-->", "", text, flags=re.DOTALL).splitlines() if re.match(r"## [^<]+$", line)]


class ShortExamplesTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        (self.root / "機能").mkdir()
        shutil.copytree(SKILLS / SYSTEM / "assets/examples/全体.assets", self.root / "全体.assets")
        for skill in (FEATURE, SYSTEM, COMPARISON):
            for source in examples(skill):
                inside = skill == FEATURE
                text = source.read_text(encoding="utf-8")
                text = text.replace(f"../../../{FEATURE}/assets/examples/", "" if inside else "機能/")
                for other in (SYSTEM, COMPARISON):
                    text = text.replace(f"../../../{other}/assets/examples/", "../" if inside else "")
                self.assertNotIn("assets/examples/", text)
                (self.root / ("機能" if inside else "") / source.name).write_text(text, encoding="utf-8")

    def test_examples_pass_the_checks_as_one_design(self):
        pages = sorted((self.root / "機能").glob("*.md"))
        self.assertTrue(pages)
        for checker, page in [(SYSTEM_CHECK, self.root / "全体.md"), *((FEATURE_CHECK, page) for page in pages)]:
            with self.subTest(page.name):
                result = run(checker, page)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertNotIn("未確認", result.stdout)

    def test_broken_example_is_rejected(self):
        for checker, page in ((SYSTEM_CHECK, self.root / "全体.md"), (FEATURE_CHECK, self.root / "機能/苗の申込み.md")):
            text = page.read_text(encoding="utf-8")
            for broken in (text.replace("## どう確かめたか\n", "", 1), text.replace("| 確かめていない。", "| 後で確かめる。", 1)):
                with self.subTest(page.name):
                    self.assertNotEqual(broken, text)
                    page.write_text(broken, encoding="utf-8")
                    self.assertEqual(run(checker, page).returncode, 1)
            page.write_text(text, encoding="utf-8")

    def test_comparison_has_every_fixed_section(self):
        template = SKILLS / COMPARISON / "assets/templates/design-comparison.md"
        for source in examples(COMPARISON):
            self.assertEqual(headings(source.read_text(encoding="utf-8")), headings(template.read_text(encoding="utf-8")))

    def test_examples_are_short_and_chosen_from_one_place(self):
        for skill in (FEATURE, SYSTEM, COMPARISON):
            listed = re.findall(r"\]\(assets/examples/([^)#]+)\)", (SKILLS / skill / "SKILL.md").read_text(encoding="utf-8"))
            self.assertEqual(sorted(listed), sorted(source.name for source in examples(skill)), skill)
            for source in examples(skill):
                self.assertLessEqual(len(source.read_text(encoding="utf-8")), LIMIT, source.name)


if __name__ == "__main__":
    unittest.main()
