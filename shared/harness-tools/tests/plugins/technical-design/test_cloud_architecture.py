"""構成の資料の検査が、編集できる構成図を持つ資料を通し、表示か編集のできない資料を落とすことを確かめる。"""

import base64
import json
import subprocess
import sys
import tempfile
import unittest
import zlib
from html import escape
from pathlib import Path
from urllib.parse import quote


SKILL = Path(__file__).resolve().parents[5] / "plugins/technical-design/skills/formulate-cloud-architecture"
CHECKER = SKILL / "scripts/architecture.py"
EXAMPLES = SKILL.parents[1] / "internal/worked-examples/examples"

LINK = "cloud.assets/infrastructure.drawio.svg"
FIGURE = f"![構成図。予約API が予約データベースへ書く]({LINK})"
ROOT_CELLS = '<mxCell id="0"/><mxCell id="1" parent="0"/>'
SHAPE = '<mxCell id="2" value="予約API" vertex="1" parent="1"/>'


def model(cells):
    return f"<mxGraphModel><root>{cells}</root></mxGraphModel>"


def compressed(text):
    compressor = zlib.compressobj(wbits=-15)
    return base64.b64encode(compressor.compress(quote(text).encode()) + compressor.flush()).decode()


def svg(page):
    definition = f"<mxfile><diagram>{page}</diagram></mxfile>"
    return f'<svg xmlns="http://www.w3.org/2000/svg" content="{escape(definition)}"/>'


EDITABLE = svg(model(ROOT_CELLS + SHAPE))


def check(*arguments):
    return subprocess.run([sys.executable, str(CHECKER), *map(str, arguments)], capture_output=True, text=True)


class CloudArchitectureTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "cloud.md"
        self.figure = self.path.parent / LINK
        self.figure.parent.mkdir()

    def check(self, body=FIGURE, figure=EDITABLE):
        self.path.write_text(f"# 予約の構成\n\n{body}\n\n予約API と予約データベースを置く。\n", encoding="utf-8")
        self.figure.write_text(figure, encoding="utf-8")
        return check(self.path)

    def assert_rejected(self, result, diagnostic):
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(result.stdout, "")
        self.assertIn(diagnostic, result.stderr)

    def test_all_bundled_examples(self):
        examples = sorted(EXAMPLES.glob("*/クラウドの構成.md"))
        self.assertTrue(examples, "同梱見本が無い")
        for example in examples:
            with self.subTest(example=example):
                result = check(example)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_accepted(self):
        cases = {
            "正例": {},
            "圧縮された定義": {"figure": svg(compressed(model(ROOT_CELLS + SHAPE)))},
            "外部の画像を添える": {"body": FIGURE + "\n\n![出典の図](https://example.com/figure.png)"},
            "書きかけの画像はコメントとコードに置ける": {
                "body": FIGURE + "\n\n<!-- ![案](none.drawio.svg) -->\n\n```\n![案](none.drawio.svg)\n```\n\n    ![案](none.drawio.svg)"
            },
        }
        for name, case in cases.items():
            with self.subTest(name=name):
                result = self.check(**case)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(json.loads(result.stdout)["diagrams"], [LINK])

    def test_document_without_a_usable_link_is_rejected(self):
        (self.path.parent / "photo.png").write_bytes(b"")
        (self.path.parent / "infrastructure.drawio.svg").write_text(EDITABLE, encoding="utf-8")
        for name, (body, diagnostic) in {
            "構成図が無い": ("図は後で置く。", "編集できるローカルの構成図が無い"),
            "構成図がコードの中にしか無い": (f"```\n{FIGURE}\n```", "編集できるローカルの構成図が無い"),
            "編集できない画像しか無い": ("![構成図](photo.png)", "編集できるローカルの構成図が無い"),
            "図のファイルが無い": (FIGURE.replace("infrastructure", "none"), "図のファイルが無い"),
            "二枚目の図のファイルが無い": (FIGURE + "\n\n![詳細](none.png)", "図のファイルが無い"),
            "図の置き場所が違う": (FIGURE.replace("cloud.assets/", ""), "<資料名>.assets/ に無い"),
            "代替テキストが空": (f"![]({LINK})", "代替テキストが空"),
            "絶対パスの図": (f"![構成図]({self.figure})", "相対パスで指定する"),
        }.items():
            with self.subTest(name=name):
                self.assert_rejected(self.check(body), diagnostic)

    def test_figure_that_cannot_be_edited_is_rejected(self):
        for name, (figure, diagnostic) in {
            "SVG でない": ("<html/>", "SVG 要素が無い"),
            "XML として読めない": ("<svg", "定義を読めない"),
            "定義が埋め込まれていない": ('<svg xmlns="http://www.w3.org/2000/svg"/>', "定義を読めない"),
            "圧縮された定義が壊れている": (svg("AAAA"), "定義を読めない"),
            "ページが無い": (f'<svg content="{escape("<mxfile/>")}"/>', "mxfile にページが無い"),
            "グラフの構造が無い": (svg("<mxGraphModel/>"), "グラフの構造が無い"),
            "図形も線も無い": (svg(model(ROOT_CELLS)), "編集する図形や線が無い"),
        }.items():
            with self.subTest(name=name):
                self.assert_rejected(self.check(figure=figure), diagnostic)

    def test_unreadable_input_is_not_a_passed_document(self):
        for name, (arguments, diagnostic) in {
            "引数が無い": ([], "usage:"),
            "相対パス": (["cloud.md"], "絶対パスで渡す"),
            "実在しない資料": ([self.path], "実在する資料"),
        }.items():
            with self.subTest(name=name):
                self.assert_rejected(check(*arguments), diagnostic)


if __name__ == "__main__":
    unittest.main()
