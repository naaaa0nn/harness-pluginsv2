#!/usr/bin/env python3
"""形式モデルの置き場に、形式検証の範囲が書かれているかの検査を確かめる。"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SKILL = Path(__file__).resolve().parents[5] / "plugins/business-core/skills/verify-with-model"
CHECK = SKILL / "scripts/verification_scope.py"
EXAMPLES = SKILL.parents[1] / "internal/worked-examples/examples"
TEMPLATE = SKILL / "assets/templates/verification-scope.md"
ROW = "| 三人以上の同時の申込 | 一件ずつ直す手間の方が、調べる手間より小さい | 三人目の申込者に誤った案内が出るか |"
CHECKED = "| 結果1　定員を超えない | 許さない損失1に応える | 申込、取消、取消の知らせ | 申込者3人、申込4件、10手 |"
UNCHECKED = "| <結果の番号と名前、またぐ所では不変条件の名前> | <業務の目的のどの記述か> | <行い、取消、知らせ、訂正> | <主体と件数の上限、手数> |"
EMPTY = "| <結果、行い、件数> | <何と比べて見合わないか> | <起きたら、誰に何が起きうるか> |"


class VerificationScopeTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        template = TEMPLATE.read_text(encoding="utf-8")
        self.assertEqual(template.count(EMPTY), 1)
        self.assertEqual(template.count(UNCHECKED), 1)
        self.scope = template.replace(EMPTY, ROW).replace(UNCHECKED, CHECKED)
        self.write("業務領域/予約/README.md", "業務領域ID: `RESERVATION`\n")
        self.write("業務領域/予約/形式検証/定員.als", "")
        self.write("業務領域/予約/形式検証/形式検証の範囲.md", self.scope)

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def expect(self, status, message="", root=None):
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(root or self.root)], capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def expect_scope(self, text, status, message=""):
        self.assertNotEqual(text, self.scope)
        self.write("業務領域/予約/形式検証/形式検証の範囲.md", text)
        self.expect(status, message)

    def test_declared_scope_is_accepted(self):
        self.expect(0)

    def test_bundled_examples_are_accepted(self):
        self.assertTrue(list(EXAMPLES.rglob("形式検証の範囲.md")))
        self.expect(0, root=EXAMPLES)

    def test_model_without_scope_is_rejected(self):
        for name in ("業務領域/返金/形式検証/返金.als", "業務連携/形式検証/すれ違い.qnt"):
            with self.subTest(name):
                model = self.write(name, "")
                self.write(str(Path(name).parent / "資料.md"), "")
                self.expect(1, f"{model.parent}: 形式モデルがあるのに 形式検証の範囲.md が無い")
                self.write(str(Path(name).parent / "形式検証の範囲.md"), self.scope)
                self.expect(0)

    def test_layered_model_uses_the_scope_of_its_document_directory(self):
        self.write("業務領域/予約/形式検証/定員/core.als", "")
        self.expect(0)
        (self.root / "業務領域/予約/形式検証/形式検証の範囲.md").unlink()
        self.expect(1, "業務領域/予約: 形式モデルがあるのに")

    def test_missing_section_is_rejected(self):
        for name in ("調べること", "調べないと決めたこと"):
            with self.subTest(name):
                self.expect_scope(self.scope.replace(f"## {name}\n", ""), 1, f"「{name}」の節が無い")

    def test_checked_table_needs_a_written_row(self):
        message = "「調べること」の表に、すべての欄を書いた行が無い"
        self.expect_scope(self.scope.replace(CHECKED, UNCHECKED), 1, message)
        self.expect_scope(self.scope.replace(CHECKED + "\n", ""), 1, message)
        for value in (cell.strip() for cell in CHECKED.strip("|").split("|")):
            with self.subTest(value):
                self.expect_scope(self.scope.replace(value, "—"), 1, message)
        self.expect_scope(self.scope.replace(CHECKED, f"{CHECKED}\n{UNCHECKED}"), 0)

    def test_checked_section_needs_its_table(self):
        head, tail = self.scope.split("## 調べないと決めたこと")
        body = head.split("## 調べること")[0] + "## 調べること\n\n"
        self.expect_scope(f"{body}すべて調べた。\n\n## 調べないと決めたこと{tail}", 1, "「調べること」に表が無い")
        self.expect_scope(self.scope.replace("| 件数と手数 |", "| 範囲 |"), 1, "「調べること」の表に列が無い: 件数と手数")

    def test_unwritten_cell_is_rejected(self):
        self.expect_scope(self.scope.replace(ROW, EMPTY), 1, "「理由」が書かれていない")
        subject, reason, unknown = (cell.strip() for cell in ROW.strip("|").split("|"))
        for name, value in (("調べないこと", subject), ("理由", reason), ("分からないままのこと", unknown)):
            for blank in ("", "-", "—", "<!-- 後で書く -->"):
                with self.subTest(name, blank=blank):
                    second = ROW.replace(value, blank)
                    self.expect_scope(self.scope.replace(ROW, f"{ROW}\n{second}"), 1, f"「{name}」が書かれていない")

    def test_nothing_excluded_needs_one_line(self):
        head = self.scope.split("## 調べないと決めたこと")[0] + "## 調べないと決めたこと\n\n"
        self.expect_scope(head + "該当なし。すべての結果を調べた。\n", 0)
        for body in ("", "該当なし。\n", "該当なし。<理由>\n"):
            with self.subTest(body):
                self.expect_scope(head + body, 1, "表も「該当なし。<理由>」の一行も無い")
        self.expect_scope(self.scope.replace(ROW + "\n", ""), 1, "表に行が無い")

    def test_nothing_to_check_is_not_accepted(self):
        empty = self.root / "空"
        empty.mkdir()
        self.expect(1, "形式モデルも 形式検証の範囲.md も無い", empty)
        self.expect(2, "ディレクトリが無い", self.root / "無い")


if __name__ == "__main__":
    unittest.main()
