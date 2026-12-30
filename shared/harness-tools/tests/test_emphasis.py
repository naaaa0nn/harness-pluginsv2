#!/usr/bin/env python3
"""太字の検査が、組にならない ** を落とし、紛らわしいが正しく太字になる書き方を通すことを確かめる。"""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

CHECKER = Path(__file__).resolve().parents[1] / "tools/check-emphasis.py"


class EmphasisTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)

    def check(self, content, expected=None):
        (self.root / "資料.md").write_text(content, encoding="utf-8")
        subprocess.run(["git", "-C", str(self.root), "add", "資料.md"], check=True)
        result = subprocess.run([sys.executable, str(CHECKER), str(self.root)], text=True, capture_output=True)
        self.assertEqual(result.returncode, 1 if expected else 0, result.stdout + result.stderr)
        if expected:
            self.assertIn(expected, result.stderr)
        return result

    def test_broken(self):
        for text in (
            "**一つを選ぶ。**次の文。", "設計は、**「必ず見えるか」**で見分ける。", "語**（注）**の後",
            "**`名前`**を使う", "** 空白で始まる**", "**空白で終わる **", "**閉じない", "閉じだけ**",
            "**一つ目。**続き。** 二つ目。**", "- **項目", "> **引用。**続き", "## **見出し。**続き",
            "| **一。**二 | 三 |", "| **一 | 二** |", "**段落の終わり\n\n次の段落**", "**項目の前\n- 項目**",
        ):
            with self.subTest(text=text):
                self.check(f"# 題\n\n{text}\n", "資料.md:")

    def test_rendered(self):
        for text in (
            "**強調**。", "**強調。** 次の文。", "**強調。**", "**強調。**（注）", "「**強調**」で見分ける。",
            "**「強調」** で見分ける。", "語**強調**語", "**一**と**二**", "**`名前`** を使う", "**`名前`**、次",
            "（**強調。**）", "**強調。**\n次の行", "**改行を\nまたぐ**強調", "> **引用の\n> 続き**。",
            "- **項目**：説明\n  **続き。**", "1. **項目。** 説明", "| **一。** | **二** |", "| `a|b` | **二** |",
            "**全角空白。**　次", "***三つ***", "*一つ*",
        ):
            with self.subTest(text=text):
                self.check(f"# 題\n\n{text}\n")

    def test_places_that_are_not_rendered_as_strong(self):
        for text in (
            "`plugins/**`", "`` a`** ``", "```text\n**閉じない\n```", "  ```go\n  a ** b\n  ```",
            "<!-- **閉じない。**次 -->", "\\*\\*打ち消し", "~~~\n**\n~~~",
        ):
            with self.subTest(text=text):
                self.check(f"# 題\n\n{text}\n")
        self.check("---\ndescription: 「**」を使う\n---\n# 題\n")

    def test_every_place_is_reported(self):
        result = self.check("**一。**次\n\n正しい**二**。\n\n三\n**四。**次\n", "太字: 2 件が不合格")
        self.assertIn("資料.md:1: 太字の ** が組にならない: **一。**次", result.stderr)
        self.assertIn("資料.md:6:", result.stderr)

    def test_no_document_is_not_success(self):
        result = subprocess.run([sys.executable, str(CHECKER), str(self.root)], text=True, capture_output=True)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("検査する資料が無い", result.stderr)

    def test_untracked_documents_are_ignored(self):
        self.check("# 題\n")
        (self.root / "手元.md").write_text("**一。**次\n", encoding="utf-8")
        self.check("# 題\n")


if __name__ == "__main__":
    unittest.main()
