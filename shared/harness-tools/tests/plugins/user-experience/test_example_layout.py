#!/usr/bin/env python3
"""ユーザー体験の見本が事業ごとの一式で置かれ、指している目的と BDD が、同じ見本の中にあることを確かめる。"""
import html
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from validation_cases import staged  # noqa: E402

PACKAGE = Path(__file__).resolve().parents[5] / "plugins/product-development/user-experience"
EXAMPLES = staged("user-experience")
FIGURE = PACKAGE / "internal/wireframe-figure/scripts/check-wireframe-doc.py"
INTRODUCTION = "題材の説明.md"
KINDS = {"ユースケース": "のユースケース.md", "動線": "の動線.md", "画面": "の画面.md"}
LINK = re.compile(r"\]\(([^()#\s]+)")
LINK_TARGET = re.compile(r"\]\([^()\n]*\)")
# 題材の説明の一覧の行。動線の欄は、動線へのリンクか「無い。<理由>」である。
CASE_ROW = re.compile(r"^\| \[[^\]]+\]\(ユースケース/([^()#\s]+)のユースケース\.md\) \|[^|\n]*\| ([^|\n]*) \| ([^|\n]*) \|$", re.MULTILINE)
NO_FLOW = re.compile(r"無い。[^\s<]")
# 題材の説明の表で、目的を定める行と、ほかの資料がそれを指す番号。
ENTRY = re.compile(r"^\| (目的[1-9][0-9]*)[ \u3000]", re.MULTILINE)
POINTER = re.compile(r"目的[1-9][0-9]*")
# 決まりや要件に付けた番号。読む人は、番号を引き直さないと中身が分からない。BDD の番号だけを除く。
NUMBERED = re.compile(r"(?<![A-Za-z0-9_-])(?!BDD-)[A-Za-z]+(?:-[A-Za-z]+)*[-_][0-9]+(?![0-9A-Za-z_-])|(?:決まり|ルール|要件)[ \u3000]?[0-9]+(?![0-9]*(?:つ|件|個))")
BDD = re.compile(r"BDD-[A-Z]+(?:-[A-Z]+)*-[0-9]+")
BDD_HEADING = re.compile(r"^#+ \[(BDD-[A-Z-]+-[0-9]+)\]", re.MULTILINE)
# 「<節の名前>」（<業務の資料名>）の形で、見本の外の資料を指す所。
OUTSIDE = re.compile(r"」（[^（）\n]*(?:業務の約束|業務知識|業務連携|永続化)）")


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
    introduction = business / INTRODUCTION
    rows = {name: (flow, screens) for name, flow, screens in CASE_ROW.findall(introduction.read_text(encoding="utf-8") if introduction.is_file() else "")}
    cases = {path.name.removesuffix(KINDS["ユースケース"]) for path in business.glob("ユースケース/*.md")}
    linked = set()
    for path in sorted(business.glob("動線/*.md")):
        if path.name.removesuffix(KINDS["動線"]) not in cases:
            yield f"{path}: 同じ名前のユースケースが無い"
        linked.update((path.parent / target).resolve() for target in LINK.findall(path.read_text(encoding="utf-8")))
    for name in sorted(cases):
        flow, screens = rows.get(name, ("", ""))
        flows = [target for target in LINK.findall(flow) if target.startswith("動線/") and (business / target).is_file()]
        if (business / "動線" / f"{name}{KINDS['動線']}").is_file():
            if f"動線/{name}{KINDS['動線']}" not in flows:
                yield f"{introduction}: ユースケース「{name}」の行が、同じ名前の動線を指していない"
        elif NO_FLOW.match(flow):
            linked.update((business / target).resolve() for target in LINK.findall(screens))
        elif not flows:
            yield f"{introduction}: ユースケース「{name}」に動線が無く、「無い。<理由>」も無い"
    for path in sorted(business.glob("画面/*.md")):
        if path.resolve() not in linked:
            yield f"{path}: どの動線からも、動線の要らないユースケースからも使われていない"
    texts = [path.read_text(encoding="utf-8") for path in business.rglob("*.md")]
    for path in sorted(business.rglob("図/*.svg")):
        if not any(f"図/{path.name}" in text for text in texts):
            yield f"{path}: どの資料からも使われていない図"


def reference_problems(business):
    """見本が指す目的と BDD が同じ見本の中にあり、書いた目的がどれも使われていることを確かめる。"""
    introduction = business / INTRODUCTION
    documents = {path: path.read_text(encoding="utf-8") for path in sorted(business.rglob("*.md"))}
    entries = ENTRY.findall(documents.get(introduction, ""))
    for entry in sorted({entry for entry in entries if entries.count(entry) > 1}):
        yield f"{introduction}: 番号が重なっている: {entry}"
    scenarios = {identifier for text in documents.values() for identifier in BDD_HEADING.findall(text)}
    used = set()
    for path, text in documents.items():
        pointers = set(POINTER.findall(text))
        if path != introduction:
            used |= pointers
        for pointer in sorted(pointers - set(entries)):
            yield f"{path}: 指している番号が {INTRODUCTION} に無い: {pointer}"
        for identifier in sorted(set(BDD.findall(text)) - scenarios):
            yield f"{path}: 指している BDD が、この見本に無い: {identifier}"
        for reference in OUTSIDE.findall(text):
            yield f"{path}: 見本の外の資料を指している: {reference[1:]}"
    for entry in sorted(set(entries) - used):
        yield f"{introduction}: どの資料からも使われていない: {entry}"


def numbered_problems(business):
    """決まりや要件を、番号で指していないことを確かめる。図は、描かれた文字と編集用の定義の両方を読む。"""
    for path in sorted([*business.rglob("*.md"), *business.rglob("*.svg")]):
        text = html.unescape(html.unescape(path.read_text(encoding="utf-8")))
        if path.suffix == ".svg":
            # 図形の id などの属性は、読む人に見えない。
            text = "\n".join([*re.findall(r">([^<>]+)<", text), *re.findall(r'\b(?:value|label)="([^"]*)"', text)])
        else:
            text = LINK_TARGET.sub("]", text)
        for number in sorted(set(NUMBERED.findall(text))):
            yield f"{path}: 番号でなく、中身か名前で書く: {number}"


def problems(root):
    for business in sorted(root.iterdir()):
        if not business.is_dir():
            yield f"{business}: 事業のディレクトリの外にある"
            continue
        yield from layout_problems(business)
        yield from reference_problems(business)
        yield from numbered_problems(business)


class ExampleLayoutTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve() / "examples"
        self.business = self.root / "レンタルスペース"
        shutil.copytree(EXAMPLES / self.business.name, self.business)

    def test_bundled_examples_follow_the_layout(self):
        self.assertEqual(list(problems(EXAMPLES)), [])

    def test_missing_or_misplaced_file_is_reported(self):
        introduction = self.business / INTRODUCTION
        text = introduction.read_bytes()
        introduction.unlink()
        self.assertTrue(list(problems(self.root)))
        introduction.write_bytes(text)
        for name in ("README.md", "レンタルスペース/業務知識.md", "レンタルスペース/動線/無い目的の動線.md", "レンタルスペース/画面/使わない画面の画面.md", "レンタルスペース/画面/図/使わない図.drawio.svg"):
            with self.subTest(name):
                path = self.root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("", encoding="utf-8")
                self.assertTrue(list(problems(self.root)))
                path.unlink()
        self.assertEqual(list(problems(self.root)), [])

    def test_use_case_without_flow_needs_a_reason(self):
        path = self.business / INTRODUCTION
        text = path.read_text(encoding="utf-8")
        reason, screen = "無い。同じ画面で月を切り替えて照合する。", "[支払明細](画面/支払明細の画面.md)"
        for old, new, message in (
            (reason, "無い。", "「無い。<理由>」も無い"),
            (reason, "", "「無い。<理由>」も無い"),
            (reason, "[動線](動線/存在しない動線の動線.md)", "「無い。<理由>」も無い"),
            (screen, "該当なし", "支払明細の画面.md: どの動線からも"),
            ("[動線](動線/部屋を予約するの動線.md)", "無い。予約の詳細だけで確認できる。", "同じ名前の動線を指していない"),
        ):
            with self.subTest(new=new, old=old):
                self.assertEqual(text.count(old), 1)
                path.write_text(text.replace(old, new), encoding="utf-8")
                self.assertTrue(any(message in problem for problem in problems(self.root)))
        path.write_text(text, encoding="utf-8")
        self.assertEqual(list(problems(self.root)), [])

    def test_reference_outside_the_example_is_reported(self):
        path = sorted(self.business.glob("画面/*.md"))[0]
        text = path.read_text(encoding="utf-8")
        for extra, message in (
            ("目的999　無い目的", "に無い: 目的999"),
            ("BDD-TICKET-ENTRY-999", "この見本に無い: BDD-TICKET-ENTRY-999"),
            ("「予約と清掃」（予約の業務知識）", "見本の外の資料を指している"),
        ):
            with self.subTest(extra):
                path.write_text(f"{text}\n{extra}\n", encoding="utf-8")
                self.assertTrue(any(message in problem for problem in problems(self.root)))
        path.write_text(text, encoding="utf-8")
        self.assertEqual(list(problems(self.root)), [])

    def test_unused_or_repeated_purpose_is_reported(self):
        path = self.business / INTRODUCTION
        text = path.read_text(encoding="utf-8")
        row = next(line for line in text.splitlines() if line.startswith("| 目的1\u3000"))
        for new, message in ((row.replace("目的1\u3000", "目的999\u3000"), "使われていない: 目的999"), (row, "番号が重なっている: 目的1")):
            with self.subTest(message):
                path.write_text(text.replace(row, f"{row}\n{new}"), encoding="utf-8")
                self.assertTrue(any(message in problem for problem in problems(self.root)))

    def test_rule_number_is_reported(self):
        document = sorted(self.business.glob("画面/*.md"))[0]
        figure = sorted(self.business.glob("画面/図/*.svg"))[0]
        for path, old, new in (
            (document, "\n## ", "\n（{}）\n\n## "),
            (self.business / INTRODUCTION, "\n## ", "\n| {} | 決まり |\n\n## "),
            (figure, "</svg>", "<text>{}</text></svg>"),
            (figure, "<svg ", "<svg data-test='&lt;mxCell value=&quot;{}&quot;/&gt;' "),
        ):
            text = path.read_text(encoding="utf-8")
            for number in ("RULE-12", "NFR-3", "nfr-3", "決まり12"):
                with self.subTest(path=path.name, new=new, number=number):
                    self.assertIn(old, text)
                    path.write_text(text.replace(old, new.format(number), 1), encoding="utf-8")
                    self.assertTrue(any(problem.endswith(f"名前で書く: {number}") for problem in problems(self.root)))
            path.write_text(text, encoding="utf-8")
        self.assertEqual(list(problems(self.root)), [])

    def test_figures_match_their_documents(self):
        for kind, option in (("画面", []), ("動線", ["--ux"])):
            for path in sorted(EXAMPLES.glob(f"*/{kind}/*.md")):
                with self.subTest(path.name):
                    result = subprocess.run([sys.executable, str(FIGURE), str(path), *option], capture_output=True, text=True)
                    self.assertEqual(result.returncode, 0, result.stderr + result.stdout)


if __name__ == "__main__":
    unittest.main()
