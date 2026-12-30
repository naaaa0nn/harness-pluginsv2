"""全体の一枚の検査が、機能の一枚とつながった資料を通し、一か所だけ壊した一式をその所で落とすことを確かめる。"""

import base64
import sys
import tempfile
import unittest
import zlib
from html import escape
from pathlib import Path
from urllib.parse import quote

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parents[2])]
from design_set import CELLS, FEATURE, QUINT, RECORD, SYSTEM, SYSTEM_CHECK, changed, messages, model, run, svg, write  # noqa: E402
from validation_cases import staged  # noqa: E402

TEMPLATE = SYSTEM_CHECK.parents[1] / "assets/templates/system-design.md"
SECTIONS = ("機能の一覧", "機能をまたぐ約束", "部品と、分けた理由", "構成", "権限", "全体が止まったとき", "記録を失ったとき", "費用", "どう確かめたか", "まだ決まっていないこと")
FIGURE = "![予約と通知を一つの区画に置く](全体.assets/構成図.drawio.svg)"
FEATURE_ROW = "| [通知](機能/通知.md) | 知らせ損ねない | 二通届く |\n"
SELF = "[下の「どう確かめたか」](#どう確かめたか)"
PICTURE = "全体.assets/構成図.drawio.svg"


def compressed(text):
    compressor = zlib.compressobj(wbits=-15)
    return base64.b64encode(compressor.compress(quote(text).encode()) + compressor.flush()).decode()


def system(old, new):
    return {"全体.md": changed(SYSTEM, old, new)}


ACCEPTED = {
    "正例": {},
    "圧縮された図の定義": {PICTURE: svg(compressed(model(CELLS)))},
    "外部の画像を添える": system(FIGURE, FIGURE + "\n\n![出典の図](https://example.com/figure.png)"),
    "書きかけの画像はコメントとコードに置ける": system(FIGURE, FIGURE + "\n\n<!-- ![案](none.drawio.svg) -->\n\n```\n![案](none.drawio.svg)\n```"),
}

REJECTED = {
    "一覧に無い機能の一枚がある": ({"機能/予約.md": "# 予約\n"}, ["「機能の一覧」に無い機能の一枚がある: 予約.md"]),
    "一覧の機能の一枚が無い": (system(FEATURE_ROW, FEATURE_ROW + "| [予約](機能/予約.md) | 二重にしない | 待たせる |\n"), ["リンク先のファイルが無い: 機能/予約.md"]),
    "一覧の名前がリンクでない": (system(FEATURE_ROW, FEATURE_ROW + "| 予約 | 二重にしない | 待たせる |\n"), ["機能の名前を、機能/ の一枚へのリンクにする: 予約"]),
    "一覧に同じ機能が二度ある": (system(FEATURE_ROW, FEATURE_ROW * 2), [f"{SYSTEM.splitlines().index(FEATURE_ROW.strip()) + 1} 行目と同じ機能である: [通知](機能/通知.md)"]),
    "一覧の列が違う": (system("| 機能 | 最優先すること | 譲ること |", "| 機能 | 目標 | 譲ること |"), ["「機能の一覧」に無い機能の一枚がある: 通知.md", "「機能の一覧」を、「機能｜最優先すること｜譲ること」の一つの表にする"]),
    "譲ることが無い": (system("| 二通届く |", "| |"), ["表に空の升がある"]),
    "部品の表に空の升がある": (system("| 予約の成否 |", "| |"), ["表に空の升がある"]),
    "全体の壊れ方に戻し方が無い": (system("| 待機系へ自動で切り替わる |", "| |"), ["「戻す人と、戻し方」が書かれていない"]),
    "全体の壊れ方に確かめ方が無い": (system(SELF, "試す"), ["「確かめ方」が、見出しへのリンクでも、「確かめていない。」で始まる文でもない"]),
    "検証の記録が、無い見出しを指す": ({"形式検証/検証の記録.md": changed(RECORD, "全体.md#全体が止まったとき", "全体.md#止まったとき")}, ["リンク先に見出しが無い: ../全体.md#止まったとき"]),
    "モデルの注釈に番号が残る": ({"形式検証/再送.qnt": "// FAIL-2 を試す\n" + QUINT}, ["番号で指している。名前と、見出しへのリンクにする: FAIL-2"]),
    "題材の説明に番号が残る": ({"題材の説明.md": "# 題材\n\n| RULE-1 | 二重に貸さない |\n"}, ["番号で指している。名前と、見出しへのリンクにする: RULE-1"]),
    "図の中に番号が残る": ({PICTURE: svg(model(CELLS.replace("予約", "予約 REQ-1")))}, ["番号で指している。名前と、見出しへのリンクにする: REQ-1"]),
    "構成図が無い": (system(FIGURE, "図は後で置く。"), ["編集できるローカルの構成図が無い"]),
    "図のファイルが無い": (system(FIGURE, FIGURE.replace("構成図.", "無い.")), ["図のファイルが無い: 全体.assets/無い.drawio.svg", "リンク先のファイルが無い: 全体.assets/無い.drawio.svg"]),
    "代替テキストが空": (system(FIGURE, f"![]({PICTURE})"), [f"図の代替テキストが空: {PICTURE}"]),
}
UNEDITABLE = {
    "SVG でない": ("<html/>", "SVG 要素が無い"),
    "XML として読めない": ("<svg", "定義を読めない"),
    "定義が埋め込まれていない": ('<svg xmlns="http://www.w3.org/2000/svg"/>', "定義を読めない"),
    "圧縮された定義が壊れている": (svg("AAAA"), "定義を読めない"),
    "ページが無い": (f'<svg content="{escape("<mxfile/>")}"/>', "mxfile にページが無い"),
    "グラフの構造が無い": (svg("<mxGraphModel/>"), "グラフの構造が無い"),
    "図形も線も無い": (svg(model('<mxCell id="0"/><mxCell id="1" parent="0"/>')), "編集する図形や線が無い"),
}


class SystemDesignTest(unittest.TestCase):
    def check(self, files=None):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name).resolve()
        write(root)
        write(root, files or {})
        return run(SYSTEM_CHECK, root / "全体.md")

    def test_accepted(self):
        for name, files in ACCEPTED.items():
            with self.subTest(name):
                result = self.check(files)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("未確認: 「記録を失ったとき」に「起きること」の表が無い", result.stdout)
                self.assertNotIn("未確認: 「全体が止まったとき」", result.stdout)

    def test_rejected_only_for_the_broken_part(self):
        for name, (files, expected) in REJECTED.items():
            with self.subTest(name):
                result = self.check(files)
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertEqual(sorted(messages(result)), sorted(expected))

    def test_each_missing_section_is_reported(self):
        for name in SECTIONS:
            with self.subTest(name):
                self.assertIn(f"「{name}」の節が無い", messages(self.check(system(f"## {name}\n", "## 別の見出し\n"))))

    def test_figure_that_cannot_be_edited_is_rejected(self):
        for name, (figure, diagnostic) in UNEDITABLE.items():
            with self.subTest(name):
                result = self.check({PICTURE: figure})
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn(diagnostic, result.stderr)

    def test_feature_page_link_to_the_whole_is_followed(self):
        text = changed(FEATURE, "../全体.md#予約が成立したら必ず知らせる", "../全体.md#必ず知らせる")
        self.assertEqual(messages(self.check({"機能/通知.md": text})), ["リンク先に見出しが無い: ../全体.md#必ず知らせる"])

    def test_template_has_what_the_checker_requires_and_is_not_a_finished_page(self):
        text = TEMPLATE.read_text(encoding="utf-8")
        self.assertEqual([line[3:] for line in text.splitlines() if line.startswith("## ")], list(SECTIONS))
        found = messages(self.check({"全体.md": text}))
        self.assertTrue(any("テンプレートの欄が残っている" in message for message in found))
        self.assertFalse([message for message in found if "の節が" in message or "の表にし" in message or "一つの表に" in message], found)

    def test_unreadable_input_is_not_a_passed_document(self):
        for name, arguments in {"引数が無い": [], "相対パス": ["全体.md"], "実在しない資料": ["/none/全体.md"]}.items():
            with self.subTest(name):
                result = run(SYSTEM_CHECK, *arguments)
                self.assertEqual((result.returncode, result.stdout), (2, ""), result.stderr)

    def test_all_bundled_examples(self):
        examples = sorted(staged("technical-design").glob("*/全体.md"))
        self.assertTrue(examples, "同梱見本が無い")
        for example in examples:
            with self.subTest(example=example):
                result = run(SYSTEM_CHECK, example)
                self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
