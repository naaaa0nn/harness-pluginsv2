#!/usr/bin/env python3
"""業務の約束の検査が、場面、約束の一文、理由、手放したものの欠けと、余分な約束や見出しを拒むことを確かめる。

固定の節の抜けは test-sections.py、置き場と業務領域ID は test-domain-placement.py が確かめる。
"""

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SKILL = Path(__file__).resolve().parents[5] / "plugins/product-development/business-core/skills/formulate-business-promise"
CHECK = SKILL / "scripts/business_promise.py"
FIXTURE = Path(__file__).resolve().parent / "fixtures/section-checks/packing"
GIVEN_UP = "\n## 約束のために手放したもの\n"
PROMISE = "**受け取る人に、つぶれていない品物を渡す。**"


class BusinessPromiseTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.path = Path(work.name) / "packing/business-promise.md"
        shutil.copytree(FIXTURE, self.path.parent)
        self.text = self.path.read_text(encoding="utf-8")
        self.title, rest = self.text.split("\n", 1)
        self.scene, after = rest.split(PROMISE)
        self.reason, self.given_up = after.split(GIVEN_UP)

    def build(self, *, title=None, scene=None, promise=PROMISE, reason=None, given_up=None):
        chosen = [self.title if title is None else title, "\n", self.scene if scene is None else scene, promise,
                  self.reason if reason is None else reason, GIVEN_UP, self.given_up if given_up is None else given_up]
        return "".join(chosen)

    def expect(self, text, status, message=""):
        self.path.write_text(text, encoding="utf-8")
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(self.path)], capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def test_document_is_accepted(self):
        self.assertEqual(self.build(), self.text)
        self.expect(self.text, 0)

    def test_open_question_section_is_accepted(self):
        self.expect(self.text + "\n## 未決事項\n\n増えた箱の送料を、だれが払うか。送る人が決める。\n", 0)

    def test_bold_words_in_the_scene_are_not_promises(self):
        self.expect(self.build(scene=self.scene + "この上限を**規格**と呼ぶ。\n\n"), 0)

    def test_missing_promise_is_rejected(self):
        for promise in ("", PROMISE.strip("*"), "**品物**", "**<だれに、何を約束するか。>**", f"<!-- {PROMISE} -->"):
            with self.subTest(promise):
                self.expect(self.build(promise=promise), 1, "約束の一文が無い")

    def test_second_promise_is_rejected(self):
        self.expect(self.build(reason=self.reason + "\n**送る人に、箱の数を少なくする。** 送料を抑える。\n"), 1, "約束の一文が 2 個ある")

    def test_missing_scene_is_rejected(self):
        for scene in ("\n", "\n<!-- 場面 -->\n\n"):
            with self.subTest(scene):
                self.expect(self.build(scene=scene), 1, "場面が無い")

    def test_missing_reason_is_rejected(self):
        self.expect(self.build(reason="\n"), 1, "一番に置く理由が無い")

    def test_other_headings_are_rejected(self):
        for heading in ("## 場面", "### 箱が閉まらない"):
            with self.subTest(heading):
                self.expect(self.build(scene=f"\n{heading}\n{self.scene}"), 1, f"見出し「{heading.strip('# ')}」は置かない")
        self.expect(self.text + "\n## ほかの業務に任せること\n\n配達は、運送が決める。\n", 1, "見出し「ほかの業務に任せること」は置かない")
        self.expect(self.build(given_up="\n### 箱の数\n" + self.given_up), 1, "見出し「箱の数」は置かない")

    def test_nothing_given_up_is_rejected(self):
        for body in ("\n該当なし。何も手放していない。\n", "\n箱の数が増える。\n"):
            with self.subTest(body):
                self.expect(self.build(given_up=body), 1, "手放したものが無い")
        self.expect(self.build(given_up="\n"), 1, "中身が無い")

    def test_given_up_without_a_reason_is_rejected(self):
        extra = "**急ぎの品物でも、詰め方を変えない。**"
        self.expect(self.build(given_up=f"\n{extra}\n{self.given_up}"), 1, "手放したものに理由が無い")
        self.expect(self.build(given_up=f"{self.given_up}\n{extra}\n"), 1, "手放したものに理由が無い")
        self.expect(self.build(given_up=f"{self.given_up}\n{extra}\n\n急いで詰めると、品物が傷む。\n"), 0)

    def test_missing_repeated_or_other_title_is_rejected(self):
        self.expect(self.build(title=""), 1, "表題")
        self.expect(self.text + "\n# 別の業務の約束\n\n説明。\n", 1, "2 個ある")
        for title in ("# 箱詰め", "# の業務の約束"):
            with self.subTest(title):
                self.expect(self.build(title=title), 1, "の形でない")

    def test_unfilled_template_is_rejected(self):
        self.expect((SKILL / "assets/templates/business-promise.md").read_text(encoding="utf-8"), 1, "約束の一文が無い")


if __name__ == "__main__":
    unittest.main()
