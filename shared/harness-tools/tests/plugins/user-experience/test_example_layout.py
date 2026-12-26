#!/usr/bin/env python3
"""ユーザー体験の見本が事業ごとの一式で置かれ、指している業務の決まりが、業務コアの見本に実在することを確かめる。"""
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from example_references import CORE, EXPERIENCE as EXAMPLES, PLUGINS, reference_problems  # noqa: E402

FIGURE = PLUGINS / "user-experience/internal/wireframe-figure/scripts/check-wireframe-doc.py"
INTRODUCTION = "題材の説明.md"
KINDS = {"ユースケース": "のユースケース.md", "動線": "の動線.md", "画面": "の画面.md"}
LINK = re.compile(r"\]\(([^()#\s]+)")


def layout_problems(business):
    if not (business / INTRODUCTION).is_file():
        yield f"{business}: {INTRODUCTION} が無い"
    for path in sorted(business.iterdir()):
        if path.name not in {INTRODUCTION, *KINDS}:
            yield f"{path}: ここに置かない"
    for kind, suffix in KINDS.items():
        place = business / kind
        if not place.is_dir() or not list(place.glob(f"*{suffix}")):
            yield f"{business}: 「{kind}」が無い"
            continue
        for path in sorted(place.iterdir()):
            if not (path.is_file() and path.name.endswith(suffix) or path.is_dir() and path.name == "図" and kind != "ユースケース"):
                yield f"{path}: ここに置かない"
    cases = {path.name.removesuffix(KINDS["ユースケース"]) for path in business.glob("ユースケース/*.md")}
    linked = set()
    for path in sorted(business.glob("動線/*.md")):
        if path.name.removesuffix(KINDS["動線"]) not in cases:
            yield f"{path}: 同じ名前のユースケースが無い"
        linked.update((path.parent / target).resolve() for target in LINK.findall(path.read_text(encoding="utf-8")))
    for path in sorted(business.glob("画面/*.md")):
        if path.resolve() not in linked:
            yield f"{path}: どの動線からも使われていない"
    texts = [path.read_text(encoding="utf-8") for path in business.rglob("*.md")]
    for path in sorted(business.rglob("図/*.svg")):
        if not any(f"図/{path.name}" in text for text in texts):
            yield f"{path}: どの資料からも使われていない図"


def problems(root):
    for business in sorted(root.iterdir()):
        if not business.is_dir():
            yield f"{business}: 事業のディレクトリの外にある"
            continue
        yield from layout_problems(business)
        yield from reference_problems(business, CORE)


class ExampleLayoutTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve() / "examples"
        shutil.copytree(EXAMPLES, self.root)
        self.business = self.root / "電子チケット"

    def test_bundled_examples_follow_the_layout(self):
        self.assertEqual({path.name for path in EXAMPLES.iterdir()}, {path.name for path in CORE.iterdir()})
        self.assertEqual(list(problems(EXAMPLES)), [])

    def test_missing_or_misplaced_file_is_reported(self):
        introduction = self.business / INTRODUCTION
        text = introduction.read_bytes()
        introduction.unlink()
        self.assertTrue(list(problems(self.root)))
        introduction.write_bytes(text)
        for name in ("README.md", "電子チケット/業務知識.md", "電子チケット/動線/無い目的の動線.md", "電子チケット/画面/使わない画面の画面.md", "電子チケット/画面/図/使わない図.drawio.svg"):
            with self.subTest(name):
                path = self.root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                path.unlink()
        self.assertEqual(list(problems(self.root)), [])

    def test_unknown_business_rule_is_reported(self):
        path = sorted(self.business.glob("ユースケース/*.md"))[0]
        text = path.read_text(encoding="utf-8")
        for extra in ("BDD-TICKET-ISSUING-999", "「結果9　無い結果」（譲渡と発券の業務の目的）"):
            with self.subTest(extra):
                path.write_text(f"{text}\n{extra}\n", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
        path.write_text(text, encoding="utf-8")

    def test_figures_match_their_documents(self):
        for kind, option in (("画面", []), ("動線", ["--ux"])):
            for path in sorted(EXAMPLES.glob(f"*/{kind}/*.md")):
                with self.subTest(path.name):
                    result = subprocess.run([sys.executable, str(FIGURE), str(path), *option], capture_output=True, text=True)
                    self.assertEqual(result.returncode, 0, result.stderr + result.stdout)


if __name__ == "__main__":
    unittest.main()
