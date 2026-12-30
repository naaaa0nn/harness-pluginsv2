#!/usr/bin/env python3
"""業務連携の検査を、同梱見本全件と読み取りを壊す入力で確かめる。"""

import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from validation_cases import staged  # noqa: E402

ROOT = Path(__file__).resolve().parents[5]
SKILL = ROOT / "plugins/product-development/business-core/skills/formulate-business-collaboration"
WORKED = staged("business-core")
NAME = re.compile(r"^業務連携ID: `([A-Z-]+)`$", re.MULTILINE)
CHECKER = SKILL / "scripts/business_collaboration.py"
SCENARIO = """# 受付の取り決め

業務連携ID: `ROOM-RESERVATION`

## 概要

該当なし。検査の題材なので扱わない。

## 出来事と業務への影響

該当なし。検査の題材なので扱わない。

## 連携する事実と識別方法

該当なし。検査の題材なので扱わない。

## 依頼には、受付が答える

該当なし。検査の題材なので扱わない。

## 常に成り立つ条件

該当なし。検査の題材なので扱わない。

## 誤解しやすい点

該当なし。検査の題材なので扱わない。

## BDD

### [BDD-ROOM-RESERVATION-001] 受付を確かめる

```gherkin
Given: 依頼が届いている
When: 受付を確かめる
Then: 依頼の受付が分かる
```

## 未決事項

該当なし。検査の題材なので扱わない。
"""


def check_names(*directories):
    return subprocess.run(
        [sys.executable, "-I", str(CHECKER), "check-names", *map(str, directories)], capture_output=True, text=True,
    )


def check(path):
    return subprocess.run(
        [sys.executable, str(CHECKER), "check", str(path)], capture_output=True, text=True,
    )


class BusinessCollaborationTest(unittest.TestCase):
    def test_all_bundled_examples(self):
        examples = sorted(WORKED.glob("*/業務連携/*の業務連携.md"))
        self.assertTrue(examples, "同梱見本が見つからない")
        for example in examples:
            with self.subTest(example=example):
                result = check(example)
                self.assertEqual(0, result.returncode, result.stderr)

    def test_example_using_domain_sequence_is_rejected(self):
        """見本ごとに、名前か番号を業務領域から借りると落ちる。"""
        examples = sorted(WORKED.glob("*/業務連携/*の業務連携.md"))
        self.assertTrue(examples, "同梱見本が見つからない")
        with tempfile.TemporaryDirectory() as folder:
            for example in examples:
                text = example.read_text(encoding="utf-8")
                name = NAME.search(text)[1]
                borrowed = {
                    "ID": text.replace(f"[BDD-{name}-001]", "[BDD-ROOM-ENTRY-012]"),
                    "宣言": text.replace(f"業務連携ID: `{name}`", "業務領域ID: `ROOM-ENTRY`"),
                    "両方の宣言": f"業務領域ID: `ROOM-ENTRY`\n\n{text}",
                }
                for kind, body in borrowed.items():
                    with self.subTest(example=example.name, kind=kind):
                        self.assertNotEqual(body, text)
                        path = Path(folder) / example.name
                        path.write_text(body, encoding="utf-8")
                        result = check(path)
                        self.assertEqual(1, result.returncode, result.stderr)
                        self.assertIn("宣言", result.stderr)

    def test_example_inside_a_domain_directory_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            shutil.copytree(WORKED, root / "examples")
            examples = sorted((root / "examples").glob("*/業務連携/*の業務連携.md"))
            self.assertTrue(examples, "同梱見本が見つからない")
            for example in examples:
                with self.subTest(example=example.name):
                    self.assertEqual(0, check(example).returncode)
                    domain = sorted((example.parents[1] / "業務領域").iterdir())[0]
                    moved = domain / example.name
                    example.rename(moved)
                    result = check(moved)
                    moved.rename(example)
                    self.assertEqual(1, result.returncode)
                    self.assertIn("業務連携が業務領域のディレクトリの中にある", result.stderr)

    def test_names(self):
        result = check_names(WORKED)
        self.assertEqual(0, result.returncode, result.stderr)
        overlapping = {
            "別の業務連携": ("b.md", SCENARIO),
            "ユースケース": ("b.md", "ユースケースID: `ROOM-RESERVATION`\n"),
            "業務領域": ("room/README.md", "業務領域ID: `ROOM-RESERVATION`\n"),
        }
        for kind, (name, body) in overlapping.items():
            with self.subTest(kind=kind), tempfile.TemporaryDirectory() as folder:
                root = Path(folder)
                (root / "a.md").write_text(SCENARIO, encoding="utf-8")
                self.assertEqual(0, check_names(root).returncode)
                (root / name).parent.mkdir(exist_ok=True)
                (root / name).write_text(body, encoding="utf-8")
                (root / name).with_name("c.md").write_text("# 資料\n", encoding="utf-8")
                result = check_names(root)
                self.assertEqual(1, result.returncode)
                self.assertIn("業務連携の名前 ROOM-RESERVATION が重なっている", result.stderr)

    def test_diagram_points_to_a_scenario_or_a_heading(self):
        figure = """
### 届いた依頼は、翌日までに答える

翌日までに答える。

```mermaid
sequenceDiagram
    actor A as 係
    participant B as 受付
    A->>B: 依頼
    B-->>A: 答え
    Note over A,B: RESULT
```
"""
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "連携.md"
            for result, status in (("BDD-ROOM-RESERVATION-001", 0), ("未決", 0), ("「届いた依頼は、翌日までに答える」", 0),
                                   ("BDD-ROOM-RESERVATION-009", 1), ("「届いた依頼は、当日中に答える」", 1), ("答える", 1)):
                with self.subTest(result=result):
                    path.write_text(SCENARIO.replace("## 常に成り立つ条件", figure.replace("RESULT", result) + "\n## 常に成り立つ条件"), encoding="utf-8")
                    checked = check(path)
                    self.assertEqual(status, checked.returncode, checked.stderr)

    def test_check_accepts_wording_changes_and_retired_numbers(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "連携.md"
            second = SCENARIO.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-004")
            path.write_text(
                SCENARIO.replace("# 受付の取り決め", "# 集荷").replace("## いつも", "## 引き渡しを確かめる\n\n届いた順に確かめる。\n\n## いつも") + "\n"
                + second.replace("依頼の受付が分かる", "受付済みと確認できる"),
                encoding="utf-8",
            )
            result = check(path)
            self.assertEqual(0, result.returncode, result.stderr)

    def test_sections_out_of_order_are_rejected(self):
        """固定の節の順を替えるか、取り決めを真ん中の外に置くと落ちる。"""
        middle = "## 依頼には、受付が答える\n\n該当なし。検査の題材なので扱わない。\n\n"
        always = "## 常に成り立つ条件\n\n該当なし。検査の題材なので扱わない。\n\n"
        cases = [
            (SCENARIO.replace(always, "").replace("## 概要", always + "## 概要"), "より後にある"),
            (SCENARIO.replace(middle, "") + "\n" + middle, "真ん中の節の場所の外にある"),
            (SCENARIO.replace(middle, ""), "一つも無い"),
        ]
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "連携.md"
            for source, message in cases:
                with self.subTest(message):
                    self.assertNotEqual(source, SCENARIO)
                    path.write_text(source, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(1, result.returncode, result.stderr)
                    self.assertIn(message, result.stderr)

    def test_check_rejects_unreadable_scenarios(self):
        cases = [
            (SCENARIO.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-000"), "番号が 0"),
            (SCENARIO.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-01"), "3桁以上"),
            (SCENARIO + "\n" + SCENARIO.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-0001"), "重複"),
            (SCENARIO.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-BC-001"), "持っていない"),
            (SCENARIO.replace("[BDD-ROOM-RESERVATION-001] ", ""), "対応する BDD ID が無い"),
            (SCENARIO.replace("Then:", "When:"), "When が二つ以上"),
            (SCENARIO.replace("Then:", "And:"), "When の後に And を置かない"),
        ]
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "連携.md"
            for source, message in cases:
                with self.subTest(message=message, source=source):
                    path.write_text(source, encoding="utf-8")
                    result = check(path)
                    self.assertEqual(1, result.returncode, result.stderr)
                    self.assertIn(message, result.stderr)

    def test_check_rejects_link_to_missing_id(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            path = root / "連携.md"
            owner = root / "根拠.md"
            owner.write_text(SCENARIO.replace("BDD-ROOM-RESERVATION-001", "BDD-ROOM-RESERVATION-001"), encoding="utf-8")
            path.write_text("[BDD-ROOM-RESERVATION-004](根拠.md)\n\n" + SCENARIO, encoding="utf-8")
            result = check(path)
            self.assertEqual(1, result.returncode, result.stderr)
            self.assertIn("参照した資料に BDD-ROOM-RESERVATION-004 が無い", result.stderr)


if __name__ == "__main__":
    unittest.main()
