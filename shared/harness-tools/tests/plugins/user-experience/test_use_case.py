"""ユースケースの検査入口と同梱見本を確かめる。"""

import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from validation_cases import staged  # noqa: E402

PACKAGE = Path(__file__).resolve().parents[5] / "plugins/product-development/user-experience"
SKILL = PACKAGE / "skills/formulate-use-case"
EXAMPLES = staged("user-experience")
CHECKER = SKILL / "scripts/use_case.py"
BDD_IDS = PACKAGE / "internal/bdd/scripts/bdd_ids.py"
NAME = re.compile(r"^ユースケースID: `([A-Z-]+)`$", re.MULTILINE)


CASE = """\
# 集合場所を知る

ユースケースID: `MEETING-POINT`

## 目的と達成条件

木村は参加する回の集合場所を確かめる。

**関わる目的** 「目的1　参加者は、集まる場所が分かる」（参加案内の説明）

## 判断に使うこと

該当なし。検査の題材なので扱わない。

## やりとり

該当なし。検査の題材なので扱わない。

## 未達と回復

該当なし。検査の題材なので扱わない。

## 照合・決定待ち

該当なし。検査の題材なので扱わない。

## 場面

### [BDD-MEETING-POINT-001] 集合場所を確認する

```gherkin
Given: 木村は参加する回を選んだ
When: 木村はその回の案内を確認する
Then: 木村は集合場所が分かる
```
"""


def check(path):
    return subprocess.run(
        [sys.executable, str(CHECKER), "check", str(path)],
        capture_output=True,
        text=True,
    )


def check_names(*directories):
    return subprocess.run(
        [sys.executable, "-I", str(CHECKER), "check-names", *map(str, directories)],
        capture_output=True,
        text=True,
    )


class UseCaseTest(unittest.TestCase):
    def test_purpose_reference_format(self):
        original = "「目的1　参加者は、集まる場所が分かる」（参加案内の説明）"
        cases = {
            "資料名で参照": (original, None),
            "別の目的も参照": (original + "、[目的2 日時が分かる](案内.md#目的2日時が分かる)", None),
            "未決の一件": ("未決。集合場所が未定の回に、参加者がどこへ行けばよいか分からない。", None),
            "句点で終わる": (original + "。", None),
            "名前に鉤括弧がある": ("「目的1　「読めない」と「無い」を見分けられる」（閲覧の説明）", None),
            "太字の未決": ("**未決**。集合場所が未定の回に、どこへ行けばよいか分からない。", None),
            "参照と未決が並ぶ": (original + "、未決。日時の変更を知る目的が無い。", None),
            "箇条書き": (f"\n\n- {original}\n- 「目的2　日時が分かる」（参加案内の説明）", None),
            "後に説明が続く": (original + "\n\n参加する回を選んでいれば始められる。", None),
            "渡された資料の名前で参照": (original.replace("参加案内の説明", "題材の説明"), None),
            "リンク先の表の目的": ("[目的3　持ち物が分かる](案内.md#目的)", None),
            "同じ資料の中の目的": ("[目的4　帰る時刻が分かる](#目的4帰る時刻が分かる)\n\n| 目的4　帰る時刻が分かる |", None),
            "番号の無い見出しを参照": ("[集合場所が分かる](案内.md#集合場所が分かる)", None),
            "番号の無い見出しが存在しない": ("[集合場所が分かる](案内.md#存在しない)", "見出しが無い"),
            "番号の無い参照に見出しが指定されていない": ("[集合場所が分かる](案内.md)", "番号と名前"),
            "リンク先に番号が無い": ("[目的9　日時が分かる](案内.md#目的)", "参照先に無い"),
            "リンク先と名前が違う": ("[目的2　場所が分かる](案内.md#目的)", "参照先に無い"),
            "同じ資料の中に無い": ("[目的4　帰る時刻が分かる](#目的4帰る時刻が分かる)", "参照先に無い"),
            "リンク先の資料が無い": ("[目的2　日時が分かる](無い.md#目的)", "読めない"),
            "目的を書いた資料が無い": ("資料なし。参加者は、集まる場所が分かる必要がある。案内係の木村に確かめた。", None),
            "資料なしの目的が無い": ("資料なし。", "番号と名前"),
            "番号が無い": (original.replace("目的1　", ""), "番号と名前"),
            "番号の前が目的でない": (original.replace("目的1", "問題1"), "番号と名前"),
            "名前が無い": (original.replace("　参加者は、集まる場所が分かる", ""), "番号と名前"),
            "ひな形のまま": ("「目的<番号>　<名前>」（<目的を書いた資料の名前>）", "番号と名前"),
            "該当なし": ("該当なし。関わる目的が無い。", "番号と名前"),
            "未決の根拠が無い": ("未決。", "一件を書く"),
            "太字の未決の根拠が無い": ("**未決**。", "一件を書く"),
        }
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "use-case.md"
            path.with_name("案内.md").write_text("## 集合場所が分かる\n\n## 目的2　日時が分かる\n\n| 目的3　持ち物が分かる |\n", encoding="utf-8")
            for name, (value, diagnostic) in cases.items():
                with self.subTest(name=name):
                    path.write_text(CASE.replace(original, value), encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1 if diagnostic else 0, result.stderr)
                    self.assertIn(diagnostic or "", result.stderr)

    def test_all_bundled_examples(self):
        examples = sorted(EXAMPLES.rglob("*のユースケース.md"))
        self.assertTrue(examples, "同梱見本が無い")
        for example in examples:
            with self.subTest(example=example):
                result = check(example)
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_example_using_domain_sequence_is_rejected(self):
        """見本ごとに、名前か番号を業務領域から借りると落ちる。"""
        with tempfile.TemporaryDirectory() as directory:
            for example in sorted(EXAMPLES.rglob("*のユースケース.md")):
                text = example.read_text(encoding="utf-8")
                name = NAME.search(text)[1]
                borrowed = {
                    "ID": text.replace(f"[BDD-{name}-001]", "[BDD-LIBRARY-LOAN-012]"),
                    "宣言": text.replace(f"ユースケースID: `{name}`", "業務領域ID: `LIBRARY-LOAN`"),
                }
                for kind, body in borrowed.items():
                    with self.subTest(example=example.name, kind=kind):
                        self.assertNotEqual(body, text)
                        path = Path(directory) / example.name
                        path.write_text(body, encoding="utf-8")
                        result = check(path)
                        self.assertEqual(result.returncode, 1)
                        self.assertIn("宣言", result.stderr)

    def test_example_inside_a_domain_directory_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "README.md").write_text("業務領域ID: `ROOM-RESERVATION`\n", encoding="utf-8")
            for example in sorted(EXAMPLES.rglob("*のユースケース.md")):
                with self.subTest(example=example.name):
                    path = root / example.name
                    path.write_text(example.read_text(encoding="utf-8"), encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1)
                    self.assertIn("ユースケースが業務領域のディレクトリの中にある", result.stderr)

    def test_bundled_names_are_unique(self):
        result = check_names(EXAMPLES)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_bundled_examples_have_unique_ids(self):
        result = subprocess.run([sys.executable, "-I", str(BDD_IDS), str(EXAMPLES)], capture_output=True, text=True)
        self.assertIn("重複 0 / 宣言の重なり 0 / 形が違う見出し 0", result.stdout, result.stderr)

    def test_names(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            cases, domain = root / "cases", root / "domains/room"
            cases.mkdir()
            domain.mkdir(parents=True)
            (cases / "a.md").write_text(CASE, encoding="utf-8")
            (domain / "README.md").write_text("業務領域ID: `ROOM-RESERVATION`\n", encoding="utf-8")
            (domain / "knowledge.md").write_text("# 予約\n", encoding="utf-8")
            self.assertEqual(check_names(cases, root / "domains").returncode, 0)

            (cases / "b.md").write_text(CASE.replace("-001", "-002"), encoding="utf-8")
            result = check_names(cases)
            self.assertEqual(result.returncode, 1)
            self.assertIn("MEETING-POINT が重なっている", result.stderr)

            (cases / "b.md").write_text(CASE.replace("MEETING-POINT", "ROOM-RESERVATION"), encoding="utf-8")
            self.assertEqual(check_names(cases).returncode, 0)
            result = check_names(cases, root / "domains")
            self.assertEqual(result.returncode, 1)
            self.assertIn("ROOM-RESERVATION が重なっている", result.stderr)

            self.assertEqual(check_names(root / "domains").returncode, 2)
            self.assertEqual(check_names(root / "missing").returncode, 2)

    def test_bdd_format(self):
        accepted = {
            "本文と場面名の言い換え": CASE.replace("# 集合場所を知る", "# 当日の案内を読む").replace(
                "集合場所を確認する", "どこに集まるかが分かる"
            ),
            "改訂で欠番になった番号は振り直さない": CASE.replace("BDD-MEETING-POINT-001", "BDD-MEETING-POINT-009"),
        }
        rejected = {
            "桁の違う重複": (CASE + "\n" + CASE.replace("BDD-MEETING-POINT-001", "BDD-MEETING-POINT-0001"), "重複"),
            "3桁未満": (CASE.replace("BDD-MEETING-POINT-001", "BDD-MEETING-POINT-01"), "3桁"),
            "番号0": (CASE.replace("BDD-MEETING-POINT-001", "BDD-MEETING-POINT-000"), "番号が 0"),
            "資料の種類の略号だけの形": (CASE.replace("BDD-MEETING-POINT-001", "BDD-UJ-001"), "持っていない"),
            "業務領域の連番を使う": (CASE.replace("BDD-MEETING-POINT-001", "BDD-ROOM-RESERVATION-005"), "一致しない"),
            "宣言が無い": (CASE.replace("ユースケースID: `MEETING-POINT`", ""), "ユースケースID の宣言が一つ必要"),
            "業務領域ID だけを名乗る": (CASE.replace("ユースケースID", "業務領域ID"), "ユースケースID の宣言が一つ必要"),
            "業務領域ID も名乗る": ("業務領域ID: `ROOM-RESERVATION`\n" + CASE, "業務領域ID を宣言している"),
            "名前が二つ": ("ユースケースID: `OTHER`\n" + CASE, "ユースケースID の宣言が一つ必要"),
            "種別の入った形": (CASE.replace("BDD-MEETING-POINT-001", "BDD-MEETING-POINT-UJ-001"), "持っていない"),
            "見出しのない Gherkin": (CASE.replace("### [BDD-MEETING-POINT-001] 集合場所を確認する", ""), "対応する"),
            "空の When": (CASE.replace("When: 木村はその回の案内を確認する", "When:"), "内容を伴う一行"),
            "When と Then の逆転": (
                CASE.replace("When: 木村はその回の案内を確認する", "Then: 木村は案内を読む")
                .replace("Then: 木村は集合場所が分かる", "When: 木村は案内を確認する"),
                "この順に",
            ),
        }
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "use-case.md"
            for name, body in accepted.items():
                with self.subTest(name=name):
                    path.write_text(body, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 0, result.stderr)
            for name, (body, diagnostic) in rejected.items():
                with self.subTest(name=name):
                    path.write_text(body, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1, result.stderr)
                    self.assertIn(diagnostic, result.stderr)

    def test_sequence_diagram(self):
        figure = """
```mermaid
sequenceDiagram
    actor K as 木村
    participant S as 案内
    K->>S: 選んだ回の案内を確認する
    S--xK: 集合場所
    S-->>K: 集合場所
    Note over K,S: BDD-MEETING-POINT-001
```
"""
        cases = {
            "場面とそろう": (figure, None),
            "宣言の無い相手": (figure.replace("S--xK", "T--xK"), "宣言されていない"),
            "この資料に無い場面": (figure.replace("POINT-001", "POINT-002"), "場面に無い"),
            "場面を指さない": (figure.replace("BDD-MEETING-POINT-001", "完了"), "見出しの名前も無い"),
            "結果を定めた見出しを指す": (figure.replace("BDD-MEETING-POINT-001", "「未達と回復」のとおり"), None),
            "無い見出しを指す": (figure.replace("BDD-MEETING-POINT-001", "「集合の決まり」のとおり"), "見出しの名前も無い"),
            "見出しの名前を囲まない": (figure.replace("BDD-MEETING-POINT-001", "未達と回復"), "見出しの名前も無い"),
            "分岐をまとめた図": (figure.replace("    S--xK: 集合場所\n", "    alt 届かない\n    S--xK: 集合場所\n    end\n"), "結末ごとに図を分ける"),
            "やりとりしない人": (figure.replace("    K->>S", "    actor X as 係員\n    K->>S"), "やりとりしていない"),
        }
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "use-case.md"
            for name, (body, diagnostic) in cases.items():
                with self.subTest(name=name):
                    path.write_text(CASE + body, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1 if diagnostic else 0, result.stderr)
                    self.assertIn(diagnostic or "", result.stderr)

    def test_bdd_reference(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "use-case.md"
            source = path.with_name("upstream.md")
            source.write_text("## [BDD-ROOM-RESERVATION-012] 参照先\n", encoding="utf-8")
            path.write_text(CASE + "\n[BDD-ROOM-RESERVATION-0012](upstream.md)\n", encoding="utf-8")
            result = check(path)
            self.assertEqual(result.returncode, 0, result.stderr)

            for link, diagnostic in [
                ("[BDD-ROOM-RESERVATION-999](upstream.md)", "0件"),
                ("[BDD-ROOM-RESERVATION-012](missing.md)", "参照先を読めない"),
            ]:
                with self.subTest(link=link):
                    path.write_text(CASE + f"\n{link}\n", encoding="utf-8")
                    result = check(path)
                    self.assertEqual(result.returncode, 1, result.stderr)
                    self.assertIn(diagnostic, result.stderr)


if __name__ == "__main__":
    unittest.main()
