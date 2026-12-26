#!/usr/bin/env python3
"""技術設計の見本が事業ごとの一式で置かれ、指している業務の決まりと、要求する保証への答えがそろうことを確かめる。"""
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from example_references import CORE, EXPERIENCE, PLUGINS, reference_problems  # noqa: E402

EXAMPLES = PLUGINS / "technical-design/internal/worked-examples/examples"
SOFTWARE, CLOUD = "ソフトウェアアーキテクチャ.md", "クラウドの構成.md"
DOCUMENTS = {"題材の説明.md", "非機能要件.md", "設計パターンの比較.md", SOFTWARE, CLOUD}
FIGURES = "クラウドの構成.assets"
FORMAL = "形式検証"
FORMAL_CHECK = PLUGINS / "technical-design/scripts/formal_verification.py"
IDENTIFIER = re.compile(r"\b(?:NFR|REQ|FAIL)-[0-9]+\b")


def identifiers(path):
    return set(IDENTIFIER.findall(path.read_text(encoding="utf-8")))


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
        if not (path.is_file() and (path.name.endswith("の形式検証.md") or path.suffix in (".als", ".qnt"))):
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
        yield from reference_problems(business, CORE, EXPERIENCE)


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
        path = self.business / "非機能要件.md"
        text = path.read_bytes()
        path.unlink()
        self.assertTrue(list(problems(self.root)))
        path.write_bytes(text)
        for name in ("README.md", "電子チケット/業務知識.md"):
            with self.subTest(name):
                (self.root / name).write_text("", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                (self.root / name).unlink()
        self.assertEqual(list(problems(self.root)), [])

    def test_broken_reference_is_reported(self):
        for file, extra in ((SOFTWARE, "REQ-999"), (CLOUD, "REQ-999"), (CLOUD, "NFR-999"), (SOFTWARE, "BDD-TICKET-ISSUING-999"),
                            ("非機能要件.md", "「結果9\u3000無い結果」（譲渡と発券の業務の目的）")):
            with self.subTest(file=file, extra=extra):
                path = self.business / file
                text = path.read_text(encoding="utf-8")
                path.write_text(f"{text}\n{extra}\n", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                path.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    unittest.main()
