#!/usr/bin/env python3
"""形式検証の資料が、決まりを漏れなく扱い、モデルと対応しているかの検査を確かめる。"""

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SKILL = Path(__file__).resolve().parents[5] / "plugins/business-core/skills/formulate-formal-verification"
CHECK = SKILL / "scripts/formal_verification.py"
EXAMPLES = SKILL.parents[1] / "internal/worked-examples/examples"
TEMPLATE = SKILL.parents[1] / "internal/formal-model/assets/templates/formal-verification.md"
DOCUMENT = "業務領域/1_予約/形式検証/予約の形式検証.md"
KNOWLEDGE = """# 予約の業務知識

### 状態不変条件1　予約の合計は、定員以下である

### 遷移制約
"""
PERSISTENCE = """# 予約の永続化

### [BDD-BOOKING-001] 二人が同時に予約しても、定員を超えない

### 操作が重なったとき

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
|---|---|---|
| 予約の合計 | 数え直して拒む | BDD-BOOKING-001 |
"""
TEXT = """# 予約の形式検証

## 検証すること

### 検証1　二人が同時に予約しても、定員を超えないか？

**確かめる決まり**：[状態不変条件1](../予約の業務知識.md#状態不変条件1予約の合計は定員以下である)、[BDD-BOOKING-001](../予約の永続化.md#bdd-booking-001-二人が同時に予約しても定員を超えない)

**検証する根拠**：席が無い人が来場する。

**違反とみなすこと**：予約の合計が定員より多い。

**試す操作**：二人が残りを読み、順に確定する。

**試す範囲**：申込者2人、定員1人。

**使った道具と、選んだ理由**：Quint。読んだ後の割り込みで結果が変わる。

**検証した結果**：数え直さない形で定員を超えた（`定員_直す前.qnt`）。数え直すと違反は無かった（`定員.qnt`）。

**モデル自体の検証**：

- 正常な操作が成功する：`bookedTest`。一人が予約を確定する。
- 違反が起こりうる場面に達する：`bothReadLastTest`。二人とも残り1を読む。
- 決まりを外すと違反が見つかる：数え直さないと `withinCapacity` に違反する。
- 前提に置いたこと：無い。

## 検証しないと決めたこと

### 確定した予約が変わらないこと

**対象の決まり**：[遷移制約](../予約の業務知識.md#遷移制約)

**検証しない根拠**：変える操作が一つも無い。

**分からないまま残ること**：無い。
"""
MODEL = "run bookedTest = init\nrun bothReadLastTest = init\nval withinCapacity = true\n"


class FormalVerificationTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        self.write("業務領域/1_予約/予約の業務知識.md", KNOWLEDGE)
        self.write("業務領域/1_予約/予約の永続化.md", PERSISTENCE)
        self.write("業務領域/1_予約/形式検証/定員.qnt", MODEL)
        self.write("業務領域/1_予約/形式検証/定員_直す前.qnt", MODEL)
        self.write(DOCUMENT, TEXT)

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def expect(self, status, message="", root=None):
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(root or self.root)], capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def expect_text(self, old, new, status, message=""):
        self.assertIn(old, TEXT)
        self.write(DOCUMENT, TEXT.replace(old, new))
        self.expect(status, message)

    def test_written_document_is_accepted(self):
        self.expect(0)

    def test_bundled_examples_are_accepted(self):
        self.assertTrue(list(EXAMPLES.rglob("*の形式検証.md")))
        self.expect(0, root=EXAMPLES)

    def test_untouched_template_is_rejected(self):
        self.write(DOCUMENT, TEMPLATE.read_text(encoding="utf-8"))
        self.expect(1, "が書かれていない")

    def test_model_needs_a_document(self):
        for name in ("業務領域/2_返金/形式検証/返金.als", "業務連携/形式検証/行き違い/core.qnt"):
            with self.subTest(name):
                model = self.write(name, "")
                self.expect(1, "形式モデルがあるのに")
                model.unlink()

    def test_split_model_uses_the_document_of_its_directory(self):
        self.write("業務領域/1_予約/形式検証/定員の部品/core.qnt", "")
        self.expect(0)

    def test_two_documents_are_rejected(self):
        self.write("業務領域/1_予約/形式検証/定員の形式検証.md", TEXT)
        self.expect(1, "形式検証の資料が二つ以上ある")

    def test_missing_section_is_rejected(self):
        for name in ("検証すること", "検証しないと決めたこと"):
            with self.subTest(name):
                self.expect_text(f"## {name}\n", "", 1, f"「{name}」の節が無い")

    def test_every_field_is_required(self):
        for line in TEXT.splitlines():
            if not line.startswith("**"):
                continue
            name = line[2:].split("**")[0]
            with self.subTest(name):
                if name == "モデル自体の検証":
                    continue
                self.expect_text(line + "\n", "", 1, f"「{name}」の欄が無い")
                for blank in ("", "—", "<後で書く>", "<!-- 後で書く -->"):
                    self.expect_text(line, f"**{name}**：{blank}", 1, f"「{name}」が書かれていない")

    def test_heading_must_be_a_numbered_question(self):
        heading = "検証1　二人が同時に予約しても、定員を超えないか？"
        self.expect_text(heading, "検証1　定員", 1, "の問いでない")
        self.expect_text(heading, heading.replace("検証1", "検証2"), 1, "連番でない")

    def test_every_rule_must_be_linked(self):
        for link, name in (
            ("[状態不変条件1](../予約の業務知識.md#状態不変条件1予約の合計は定員以下である)", "状態不変条件1"),
            ("[BDD-BOOKING-001](../予約の永続化.md#bdd-booking-001-二人が同時に予約しても定員を超えない)", "BDD-BOOKING-001"),
            ("[遷移制約](../予約の業務知識.md#遷移制約)", "遷移制約"),
        ):
            with self.subTest(name):
                self.expect_text(link, name, 1, f"「{name}")

    def test_rules_between_domains_must_be_linked(self):
        self.write("業務連携/取消の業務連携.md", "# 取消\n\n## 業務領域間で満たす不変条件\n\n### 許さない組み合わせ\n")
        self.write("業務連携/形式検証/定員.qnt", MODEL)
        self.write("業務連携/形式検証/定員_直す前.qnt", MODEL)
        self.write("業務連携/形式検証/取消の形式検証.md", TEXT)
        self.expect(1, "取消の業務連携.md の「許さない組み合わせ」")
        self.write("業務連携/形式検証/取消の形式検証.md", TEXT.replace("[遷移制約](../予約の業務知識.md#遷移制約)", "[許さない組み合わせ](../取消の業務連携.md#許さない組み合わせ)"))
        self.expect(0)

    def test_result_and_models_must_agree(self):
        result = next(line for line in TEXT.splitlines() if line.startswith("**検証した結果**"))
        self.expect_text(result, "**検証した結果**：違反は無かった。", 1, "モデルのファイル名が無い")
        self.expect_text(result, "**検証した結果**：まだ検証していない。", 1, "どの検証の結果にも挙がっていないモデルがある")
        self.expect_text("`定員.qnt`", "`残り.qnt`", 1, "挙げるモデルが無い: 残り.qnt")
        self.expect_text("Quint。", "Alloy。", 1, "選んだ道具でないモデル")
        self.expect_text("Quint。", "手計算。", 1, "Alloy でも Quint でもない")

    def test_model_itself_must_be_verified(self):
        self.expect_text("**モデル自体の検証**：\n", "", 1, "「モデル自体の検証」の欄が無い")
        for item in ("正常な操作が成功する", "違反が起こりうる場面に達する", "決まりを外すと違反が見つかる", "前提に置いたこと"):
            line = next(line for line in TEXT.splitlines() if line.startswith(f"- {item}"))
            with self.subTest(item):
                for blank in ("", f"- {item}：", f"- {item}：<後で書く>"):
                    self.expect_text(line, blank, 1, f"「{item}」が書かれていない")
        self.expect_text("`bookedTest`", "確かめた", 1, "実行例か性質の名前が無い")
        self.expect_text("`bookedTest`", "`定員.qnt`", 1, "実行例か性質の名前が無い")
        self.expect_text("`bookedTest`", "`booked`", 1, "結果のモデルに無い: booked")

    def test_planned_document_without_models_is_accepted(self):
        for model in self.root.rglob("*.qnt"):
            model.unlink()
        result = next(line for line in TEXT.splitlines() if line.startswith("**検証した結果**"))
        text = TEXT.replace(result, "**検証した結果**：まだ検証していない。")
        head, rest = text.split("**モデル自体の検証**：\n")
        self.write(DOCUMENT, head + "**モデル自体の検証**：まだ検証していない。\n\n## " + rest.split("## ", 1)[1])
        self.expect(0)

    def test_nothing_excluded_needs_one_line(self):
        head = TEXT.split("## 検証しないと決めたこと")[0].replace("**確かめる決まり**：", "**確かめる決まり**：[遷移制約](../予約の業務知識.md#遷移制約)、") + "## 検証しないと決めたこと\n\n"
        for body, status in (("該当なし。すべての決まりを検証する。\n", 0), ("", 1), ("該当なし。\n", 1), ("該当なし。<理由>\n", 1)):
            with self.subTest(body):
                self.write(DOCUMENT, head + body)
                self.expect(status, "" if status == 0 else "の一行も無い")

    def test_nothing_to_check_is_not_accepted(self):
        empty = self.root / "空"
        empty.mkdir()
        self.expect(1, "形式モデルも、形式検証の資料も無い", empty)
        self.expect(2, "ディレクトリが無い", self.root / "無い")


if __name__ == "__main__":
    unittest.main()
