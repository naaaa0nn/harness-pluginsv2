#!/usr/bin/env python3
"""技術設計の見本が事業ごとの一式で置かれ、前提の業務の決まりが使われ、一式の中で閉じていることを確かめる。"""
import re
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from design_set import FEATURE_CHECK, FORMAL_CHECK, PLUGIN, SYSTEM_CHECK, run, write  # noqa: E402

WORKED_EXAMPLES = PLUGIN / "internal/worked-examples"
EXAMPLES = WORKED_EXAMPLES / "examples"
SUBJECT, COMPARISON, SYSTEM = "題材の説明.md", "設計パターンの比較.md", "全体.md"
FILES, PLACES = {SUBJECT, COMPARISON, SYSTEM}, {"全体.assets", "機能", "形式検証"}
FORMAL = "形式検証"
BDD = re.compile(r"(?<![A-Za-z0-9])BDD-[A-Z]+(?:-[A-Z]+)*-[0-9]+")
OUTSIDE = re.compile(r"の業務の約束|の目的[0-9]|の結果[0-9]")


def reference_problems(business):
    """題材の説明が使われ、一式の外の資料を指していないか。"""
    texts = {path: path.read_text(encoding="utf-8") for path in sorted(business.rglob("*")) if path.suffix in (".md", ".qnt", ".als")}
    headings = "\n".join(line for text in texts.values() for line in text.splitlines() if line.startswith("#"))
    for path, text in texts.items():
        for name in sorted({name for name in BDD.findall(text) if name not in headings} | set(OUTSIDE.findall(text))):
            yield f"{path}: 一式の外の資料を指している: {name}"
        for link in re.findall(r"\]\(<?([^)#>]+)", text) if path.suffix == ".md" else []:
            if not re.match(r"[a-z]+:", link) and not (path.parent / link).resolve().is_relative_to(business.resolve()):
                yield f"{path}: 一式の外へリンクしている: {link}"
    for page in sorted((business / "機能").glob("*.md")):
        if SUBJECT not in texts[page]:
            yield f"{page}: 前提の業務の決まりへのリンクが無い"


def problems(root):
    for business in sorted(root.iterdir()):
        if not business.is_dir():
            yield f"{business}: 事業のディレクトリの外にある"
            continue
        names = {path.name for path in business.iterdir()}
        for name in sorted((FILES | PLACES) - names):
            yield f"{business}: {name} が無い"
        for name in sorted(names - FILES - PLACES):
            yield f"{business / name}: ここに置かない"
        checks = [(SYSTEM_CHECK, business / SYSTEM), *((FEATURE_CHECK, page) for page in sorted((business / "機能").glob("*.md")))]
        for result in [run(FORMAL_CHECK, "check", business), *(run(checker, path) for checker, path in checks)]:
            if result.returncode:
                yield result.stderr
        for path in sorted((business / FORMAL).glob("*")):
            if not (path.is_file() and (path.name.endswith("の形式検証.md") or path.name == "検証の記録.md" or path.suffix in (".als", ".qnt"))):
                yield f"{path}: ここに置かない"
        yield from reference_problems(business)


class ExampleLayoutTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        self.business = self.root / "予約"
        write(self.business)
        write(self.business, {SUBJECT: "# 題材\n\n## 予約\n\n二重に貸さない。\n", COMPARISON: "# 予約の設計パターンの比較\n\n分けない。\n"})
        page = self.business / "機能/通知.md"
        page.write_text(page.read_text(encoding="utf-8") + "\n- 期限を延ばすか。[題材の説明](../題材の説明.md#予約)を決めた人に聞く。\n", encoding="utf-8")

    def test_bundled_examples_follow_the_layout(self):
        listed = re.findall(r"\(examples/([^/)]+)/題材の説明\.md\)", (WORKED_EXAMPLES / "SKILL.md").read_text(encoding="utf-8"))
        self.assertEqual({path.name for path in EXAMPLES.iterdir()}, set(listed))
        self.assertEqual(list(problems(EXAMPLES)), [])

    def test_missing_or_misplaced_file_is_reported(self):
        self.assertEqual(list(problems(self.root)), [])
        for name in (SUBJECT, COMPARISON, "機能/通知.md", "形式検証/検証の記録.md"):
            with self.subTest(name):
                path = self.business / name
                text = path.read_bytes()
                path.unlink()
                self.assertTrue(list(problems(self.root)))
                path.write_bytes(text)
        for name in ("README.md", "予約/業務知識.md", "予約/形式検証/メモ.txt"):
            with self.subTest(name):
                (self.root / name).write_text("", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                (self.root / name).unlink()
        self.assertEqual(list(problems(self.root)), [])

    def test_broken_reference_is_reported(self):
        for file, extra in ((SYSTEM, "BDD-TIME-HOLD-001"), (COMPARISON, "予約の約束の目的2"), (COMPARISON, "NFR-1"),
                            (f"{FORMAL}/再送.qnt", "// RULE-9"), (SUBJECT, "[外の資料](../../業務知識.md)"), (COMPARISON, "[無い見出し](全体.md#無い)")):
            with self.subTest(file=file, extra=extra):
                path = self.business / file
                text = path.read_text(encoding="utf-8")
                path.write_text(f"{text}\n{extra}\n", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                path.write_text(text, encoding="utf-8")
        page = self.business / "機能/通知.md"
        page.write_text(page.read_text(encoding="utf-8").replace("[題材の説明](../題材の説明.md#予約)", "決まり"), encoding="utf-8")
        self.assertIn("前提の業務の決まりへのリンクが無い", "\n".join(problems(self.root)))


if __name__ == "__main__":
    unittest.main()
