"""機能の一枚の検査が、正しい資料を通し、一か所だけ壊した資料をその所で落とすことを確かめる。"""

import re
import sys
import tempfile
import unittest
from pathlib import Path

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parents[2])]
from design_set import FEATURE, FEATURE_CHECK, SYSTEM, changed, run, messages, write  # noqa: E402
from validation_cases import staged  # noqa: E402

TEMPLATE = FEATURE_CHECK.parents[1] / "assets/templates/feature-design.md"
RETRY = "    N->>M: もう一度送る\n"
ACTOR = "    actor E as 予約者\n"
LAST = "| 配信の会社が一日止まる | 予約者が成立を知らない | 渡せない件数で、10分で気づく | 担当が、窓口で知らせる | 確かめていない。店長が、その日の知らせを引き受けた |\n"
CHECKED = "[記録の「応答を失う」](../形式検証/検証の記録.md#応答を失う)"
ACCEPTANCE = "確かめていない。店長が、その日の知らせを引き受けた"
FIGURE = FEATURE[FEATURE.index("```mermaid"):FEATURE.index("## 壊れたら")]


def feature(old, new):
    return changed(FEATURE, old, new)


ACCEPTED = {
    "正例": FEATURE,
    "順番で結果が変わる所が無く、図を置かない": feature(FIGURE, ""),
    "受け取る側から返す応答": feature(RETRY, RETRY + "    M-->>N: 受け付けたという応答\n"),
    "人とのやり取りと、一つの部品の中の処理は、頼る相手に無くてよい": feature(RETRY, RETRY + "    E->>N: 届かないと言う\n    N->>N: 残す\n"),
    "別名を付けない部品": FEATURE.replace("participant N as 通知", "participant 通知").replace("N->>M", "通知->>M").replace("--xN", "--x通知"),
    "コメントの中の書きかけは読まない": FEATURE + "\n<!--\n| 起きること |\n|---|\n| <書きかけ> |\n-->\n",
    "同じ一枚の見出しで確かめる": feature(CHECKED, "[試した順序](#どう確かめたか)"),
    "山括弧で書いたリンク": feature(CHECKED, "[記録](<../形式検証/検証の記録.md#応答を失う>)"),
    "BDD の番号と、規格や AZ の名前は番号に数えない": FEATURE + "\n- BDD-A-001 の例\n- BDD-A-002 の例\n- AZ-1 に置く\n- AZ-2 に置く\n- SHA-1 は使わない\n- SHA-256 を使う\n",
    "未決を箇条書きで書く": feature("該当なし。値はすべて決まっている。", "- 送る間隔。担当が決める。"),
}

REJECTED = {
    "固定の見出しが無い": (feature("## 約束すること", "## 守ること"), ["「約束すること」の節が無い"]),
    "固定の見出しが二つある": (FEATURE + "\n## 約束すること\n\n別の約束。\n", ["「約束すること」の節が二つ以上ある"]),
    "固定の見出しに中身が無い": (feature("- **確かめた**：応答を失う順序を試した。\n", ""), ["「どう確かめたか」に中身が無い"]),
    "該当なしに理由が無い": (feature("該当なし。値はすべて決まっている。", "該当なし。"), ["「まだ決まっていないこと」の「該当なし。」に理由が無い"]),
    "題名の下に何も無い": (feature(FEATURE.splitlines()[2], ""), ["題名の下に、最優先すること、譲ること、選んだ作り方が無い"]),
    "困る人が無い": (feature("| 予約者に二通届く |", "| |"), ["「困る人と、困り方」が書かれていない"]),
    "気づき方が横線だけ": (feature("| 気づかない |", "| — |"), ["「気づき方と、かかる時間」が書かれていない"]),
    "戻し方が無い": (feature("| 通知が、残った記録から送り直す |", "| |"), ["「戻す人と、戻し方」が書かれていない"]),
    "確かめ方が無い": (feature(CHECKED, ""), ["「確かめ方」が書かれていない"]),
    "確かめ方が、確かめたとだけ言う": (feature(CHECKED, "確認済み"), ["「確かめ方」が、見出しへのリンクでも、「確かめていない。」で始まる文でもない"]),
    "確かめ方のリンクが見出しを指さない": (feature(CHECKED, "[記録](../形式検証/検証の記録.md)"), ["「確かめ方」が、見出しへのリンクでも、「確かめていない。」で始まる文でもない"]),
    "確かめていないとだけ書く": (feature(ACCEPTANCE, "確かめていない。"), ["「確かめ方」が、見出しへのリンクでも、「確かめていない。」で始まる文でもない"]),
    "引き受けた人が無い": (feature(ACCEPTANCE, "確かめていない。引き受けた"), ["「引き受けた」に、だれが、何を失うことをかが無い"]),
    "引き受けた損が無い": (feature(ACCEPTANCE, "確かめていない。店長が引き受けた"), ["「引き受けた」に、だれが、何を失うことをかが無い"]),
    "表の升の数が違う": (feature("| 気づかない ", ""), ["表の升の数が違う"]),
    "同じ壊れ方が二度ある": (feature(LAST, LAST + LAST), [f"{FEATURE.splitlines().index(LAST.strip()) + 1} 行目と同じことが起きている: 配信の会社が一日止まる"]),
    "表の列が違う": (feature("| 気づき方と、かかる時間 |", "| 気づき方 |"), ["「起きること｜困る人と、困り方｜気づき方と、かかる時間｜戻す人と、戻し方｜確かめ方」の表にし、行を書く"]),
    "ほかの表に空の升がある": (FEATURE + "\n| 時 | 件数 |\n|---|---|\n| ピーク時 | |\n", ["表に空の升がある"]),
    "リンク先のファイルが無い": (feature(CHECKED, "[記録](../形式検証/無い.md#応答を失う)"), ["リンク先のファイルが無い: ../形式検証/無い.md#応答を失う"]),
    "リンク先の見出しが無い": (feature(CHECKED, "[記録](../形式検証/検証の記録.md#無い)"), ["リンク先に見出しが無い: ../形式検証/検証の記録.md#無い"]),
    "決まりを番号で指す": (feature("途中で失敗しても", "決まりRULE-3のとおり、途中で失敗しても"), ["番号で指している。名前と、見出しへのリンクにする: RULE-3"]),
    "図の中に番号がある": (feature(RETRY, RETRY + "    Note over N,M: FAIL-1\n"), ["番号で指している。名前と、見出しへのリンクにする: FAIL-1"]),
    "別の記号で番号を付ける": (FEATURE + "\n- **GOAL-1** 速い\n- **GOAL-2** 安い\n", ["別の記号で番号を付けている。名前にする: GOAL-1"]),
    "テンプレートの欄が残る": (feature("値はすべて決まっている。", "値は<だれか>が決めた。"), ["「まだ決まっていないこと」の「該当なし。」に理由が無い", "テンプレートの欄が残っている: <だれか>"]),
    "図の相手が全体に無い": (feature(ACTOR, ACTOR + "    participant X as 請求\n"), ["図の相手が、全体の「部品と、分けた理由」にも「構成」にも無い: 請求"]),
    "図の相手を宣言していない": (feature(RETRY, RETRY + "    N->>Z: 知らせる\n"), ["図の相手が actor にも participant にも宣言されていない: Z"]),
    "図のやり取りが頼る相手に無い": (
        changed(feature(ACTOR, ACTOR + "    participant R as 予約\n"), RETRY, RETRY + "    R->>M: 直接送る\n"),
        ["図のやり取りが、全体の部品の表の「頼る相手」に無い: 予約 と 外部のメール配信"],
    ),
}


class FeatureDesignTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        self.path = self.root / "機能/通知.md"
        write(self.root)

    def check(self, text):
        self.path.write_text(text, encoding="utf-8")
        return run(FEATURE_CHECK, self.path)

    def test_accepted(self):
        for name, text in ACCEPTED.items():
            with self.subTest(name):
                result = self.check(text)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertNotIn("未確認", result.stdout)

    def test_rejected_only_for_the_broken_part(self):
        for name, (text, expected) in REJECTED.items():
            with self.subTest(name):
                result = self.check(text)
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertEqual(sorted(messages(result)), sorted(expected))

    def test_missing_failure_table(self):
        text = re.sub(r"(?m)^\|.*\n", "", FEATURE).replace("どう戻すか\n", "どう戻すか\n\n壊れない。\n")
        self.assertEqual(messages(self.check(text)), ["「壊れたら」の表が無い"])

    def test_diagnostic_points_to_the_line(self):
        text = "<!-- 二行の\nコメント -->\n" + feature("| 予約者に二通届く |", "| |")
        number = next(i for i, line in enumerate(text.splitlines(), 1) if line.startswith("| 応答を失い"))
        self.assertTrue(self.check(text).stderr.startswith(f"{self.path}:{number}: "))

    def test_what_could_not_be_compared_is_reported(self):
        system = self.root / "全体.md"
        system.write_text(changed(SYSTEM, "| 頼る相手 |", "| 備考 |"), encoding="utf-8")
        self.assertIn("未確認: 全体の部品の表に「頼る相手」の列が無い", self.check(FEATURE).stdout)
        system.unlink()
        alone = FEATURE.replace("(../全体.md#予約が成立したら必ず知らせる)", "(#送り直す)")
        self.assertIn("未確認: 全体.md が無い", self.check(alone).stdout)

    def test_template_has_what_the_checker_requires_and_is_not_a_finished_page(self):
        text = TEMPLATE.read_text(encoding="utf-8")
        for line in FEATURE.splitlines():
            if line.startswith(("## 約束", "## 壊れ", "## どう", "## まだ", "| 起きること")):
                self.assertIn(line, text.splitlines())
        found = messages(self.check(text))
        self.assertTrue(any("テンプレートの欄が残っている" in message for message in found))
        self.assertFalse([message for message in found if "の節が" in message or "の表にし" in message], found)

    def test_unreadable_input_is_not_a_passed_document(self):
        for name, arguments in {"引数が無い": [], "相対パス": ["通知.md"], "実在しない資料": [self.path.with_name("none.md")]}.items():
            with self.subTest(name):
                result = run(FEATURE_CHECK, *arguments)
                self.assertEqual((result.returncode, result.stdout), (2, ""), result.stderr)

    def test_all_bundled_examples(self):
        examples = sorted(staged("technical-design").glob("*/機能/*.md"))
        self.assertTrue(examples, "同梱見本が無い")
        for example in examples:
            with self.subTest(example=example):
                result = run(FEATURE_CHECK, example)
                self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
