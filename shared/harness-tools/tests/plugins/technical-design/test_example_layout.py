#!/usr/bin/env python3
"""技術設計の見本が事業ごとの一式で置かれ、前提の業務の決まりと、要求する保証への答えが、同じ一式の中でそろうことを確かめる。"""
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parents[5] / "plugins/technical-design"
WORKED_EXAMPLES = PLUGIN / "internal/worked-examples"
EXAMPLES = WORKED_EXAMPLES / "examples"
SUBJECT, SOFTWARE, CLOUD = "題材の説明.md", "ソフトウェアアーキテクチャ.md", "クラウドの構成.md"
DOCUMENTS = {SUBJECT, "非機能要件.md", "設計パターンの比較.md", SOFTWARE, CLOUD}
FIGURES = "クラウドの構成.assets"
FORMAL = "形式検証"
FORMAL_CHECK = PLUGIN / "skills/formulate-formal-verification/scripts/formal_verification.py"
IDENTIFIER = re.compile(r"\b(?:NFR|REQ|FAIL)-[0-9]+\b")
RULE = re.compile(r"\bRULE-[0-9]+\b")
RULE_ROW = re.compile(r"^\| (RULE-[0-9]+) \| [^|\s][^|]* \|$", re.MULTILINE)
OUTSIDE = re.compile(r"\bBDD-[A-Z]+(?:-[A-Z]+)*-[0-9]+|の業務の目的|の目的[0-9]|の結果[0-9]")


def identifiers(path):
    return set(IDENTIFIER.findall(path.read_text(encoding="utf-8")))


def rule_problems(business):
    """前提の業務の決まりが 題材の説明.md に一度ずつ書かれ、どれも使われ、一式の外の資料を指していないか。"""
    texts = {path: path.read_text(encoding="utf-8") for path in sorted(business.rglob("*")) if path.suffix in (".md", ".qnt", ".als")}
    subject = business / SUBJECT
    written = RULE_ROW.findall(texts.get(subject, ""))
    if not written:
        yield f"{subject}: 前提の業務の決まりが無い"
    for name in sorted({name for name in written if written.count(name) > 1}):
        yield f"{subject}: 同じ番号が二度ある: {name}"
    used = set()
    for path, text in texts.items():
        found = set(RULE.findall(text))
        for name in sorted(found - set(written)):
            yield f"{path}: {SUBJECT} に無い番号: {name}"
        if path != subject:
            used |= found
        for name in sorted(set(OUTSIDE.findall(text))):
            yield f"{path}: 一式の外の資料を指している: {name}"
    for name in sorted(set(written) - used):
        yield f"{subject}: どの資料も使っていない決まり: {name}"


def formal_problems(business):
    """比べたパターンを確かめた形式検証/ が、資料とモデルの検査に合格するか。"""
    place = business / FORMAL
    if not place.is_dir():
        yield f"{business}: {FORMAL}/ が無い"
        return
    result = subprocess.run([sys.executable, "-B", str(FORMAL_CHECK), "check", str(business)], capture_output=True, text=True)
    if result.returncode:
        yield f"{place}: 形式検証の検査に合格しない\n{result.stdout}{result.stderr}"
    for path in sorted(place.iterdir()):
        if not (path.is_file() and (path.name.endswith("の形式検証.md") or path.name == "検証の記録.md" or path.suffix in (".als", ".qnt"))):
            yield f"{path}: ここに置かない"


def problems(root):
    for business in sorted(root.iterdir()):
        if not business.is_dir():
            yield f"{business}: 事業のディレクトリの外にある"
            continue
        names = {path.name for path in business.iterdir()}
        for name in sorted((DOCUMENTS | {FIGURES}) - names):
            yield f"{business}: {name} が無い"
        for name in sorted(names - DOCUMENTS - {FIGURES, FORMAL}):
            yield f"{business / name}: ここに置かない"
        if DOCUMENTS <= names:
            required, answered = ({name for name in identifiers(business / file) if name.startswith("REQ-")} for file in (SOFTWARE, CLOUD))
            for name in sorted(required ^ answered):
                yield f"{business}: 要求する保証と、その答えの片方にしか無い: {name}"
            goals = identifiers(business / "非機能要件.md")
            for file in (SOFTWARE, CLOUD):
                for name in sorted(name for name in identifiers(business / file) - goals if name.startswith("NFR-")):
                    yield f"{business / file}: 非機能要件に無い番号: {name}"
        yield from formal_problems(business)
        yield from rule_problems(business)


class ExampleLayoutTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve() / "examples"
        shutil.copytree(EXAMPLES, self.root)
        self.business = self.root / "レンタルスペース"

    def test_bundled_examples_follow_the_layout(self):
        listed = re.findall(r"\(examples/([^/)]+)/題材の説明\.md\)", (WORKED_EXAMPLES / "SKILL.md").read_text(encoding="utf-8"))
        self.assertEqual({path.name for path in EXAMPLES.iterdir()}, set(listed))
        self.assertEqual(list(problems(EXAMPLES)), [])

    def test_missing_or_misplaced_file_is_reported(self):
        path = self.business / "非機能要件.md"
        text = path.read_bytes()
        path.unlink()
        self.assertTrue(list(problems(self.root)))
        path.write_bytes(text)
        for name in ("README.md", "レンタルスペース/業務知識.md"):
            with self.subTest(name):
                (self.root / name).write_text("", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                (self.root / name).unlink()
        self.assertEqual(list(problems(self.root)), [])

    def test_broken_reference_is_reported(self):
        for file, extra in ((SOFTWARE, "REQ-999"), (CLOUD, "REQ-999"), (CLOUD, "NFR-999"), (SOFTWARE, "RULE-999"),
                            (f"{FORMAL}/振込の頼み直し.qnt", "// RULE-999"), (SUBJECT, "| RULE-999 | どの資料も使わない決まり |"),
                            (SUBJECT, "| RULE-1 | 番号の重なった決まり |"), (SOFTWARE, "BDD-TIME-HOLD-001"),
                            ("非機能要件.md", "予約の約束の目的2")):
            with self.subTest(file=file, extra=extra):
                path = self.business / file
                text = path.read_text(encoding="utf-8")
                path.write_text(f"{text}\n{extra}\n", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                path.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    unittest.main()
