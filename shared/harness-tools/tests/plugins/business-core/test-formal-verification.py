#!/usr/bin/env python3
"""形式検証の資料が、決まりを漏れなく扱い、モデルと対応しているかの検査を確かめる。"""

import re
import shutil
import socket
import subprocess
import sys
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from validation_cases import staged  # noqa: E402

SKILL = Path(__file__).resolve().parents[5] / "plugins/product-development/business-core/skills/formulate-formal-verification"
CHECK = SKILL / "scripts/formal_verification.py"
EXAMPLES = staged("business-core")
SMALL = SKILL / "assets/examples"
SMALL_SOURCES = {
    "formulate-business-knowledge": "荷物の預かりの業務知識.md",
    "formulate-persistence": "荷物の預かりの永続化.md",
}
TEMPLATE = SKILL / "assets/templates/verification-record.md"
SHARED_TEMPLATE = SKILL.parents[1] / "internal/formal-model/assets/templates/verification-record.md"
PLACE = "業務領域/1_予約/形式検証"
RECORD = f"{PLACE}/検証の記録.md"
KNOWLEDGE = """# 予約の業務知識

## 常に成り立つ条件

- **予約の合計は、定員以下である。** 超えると、席に座れない人が出る。
- **確定した予約は、変わらない。** 変わると、来る人が分からなくなる。
"""
PERSISTENCE = """# 予約の永続化

### [BDD-BOOKING-001] 二人が同時に予約しても、定員を超えない

### 操作の競合

| 判定に使った事実 | 確定するまでに変わったとき | BDD |
|---|---|---|
| 予約の合計 | 数え直して拒む | BDD-BOOKING-001 |
"""
RECORDED = """# 予約の検証の記録

[予約の業務知識](../予約の業務知識.md)の、定員の決まりを調べた。

## 結論

**予約を確定する時に数え直せば、試した範囲では、定員を超えなかった。**

- **[二人が同時に予約する](#二人が同時に予約する)**：定員を超えない。数え直さないと、二人とも確定し、一人が座れない。

## 前提

| 前提にしたこと | 何を見れば確かめられるか | だれが、いつ確かめるか | 成り立たないと起きること |
|---|---|---|---|
| 数え直してから残すまで割り込まない | 二人を同時に確定させる | 作る人が、公開の前に | 座れない人が出る |

## 残存リスク

| だれに何が起きるか | もう決まっている扱い | 何で気づくか |
|---|---|---|
| 予約した人が座れない。席が壊れると起きる | 返金する | 当日の朝の点検 |

## 扱わなかったこと

- **席の場所**：数だけで決まる。

## 検証の実行方法

Quint 0.35.0 を、このディレクトリで動かす。

**条件**：3件。見つかった1件、ほかの条件か前提が防ぐ1件、未確認1件。

## 二人が同時に予約する

- **確かめる決まり**：[予約の合計は、定員以下である。](../予約の業務知識.md#常に成り立つ条件)、[BDD-BOOKING-001](../予約の永続化.md#bdd-booking-001-二人が同時に予約しても定員を超えない)
- **検証する根拠**：席が無い人が来場する。
- **違反とみなすこと**：予約の合計が定員より多い（`withinCapacity`）。
- **道具と、選んだ理由**：Quint。読んだ後の割り込みで結果が変わる。
- **試す範囲**：申込者2人、定員1人。
- **モデル**：`定員.qnt`、条件を外したものは `定員_直す前.qnt`
- **正常に終わった例**：`bookedTest`。一人が予約を確定する。
- **違反が起こりうる場面に届いた例**：`bothReadLastTest`。二人とも残り1を読む。
- **資料の例と同じ答えか**：残り1を読む例は `bothReadLastTest` と一致した。
- **前提に置いたこと**：無い。
- **省いたこと**：支払い。残りの数え方に使わない。

```sh
quint verify "定員.qnt" --backend=tlc --invariants withinCapacity
```

| 条件 | 外したモデル | 落ちた性質 | 外すと起きたこと | 結果 |
|---|---|---|---|---|
| 確定する時に数え直す | `stepAsRead` | `withinCapacity` | 二人とも残り1を読み、二人とも確定した | 見つかった |
| 一人が二度申し込まない | `stepTwice` | ― | ― | ほかの条件か前提が防ぐ：数え直しが断る |
| 前提：定員は変わらない | ― | ― | ― | 未確認：変える操作をモデルに入れていない |

## 未検証の範囲

| 確かめていないこと | 対象の決まり | 確かめない根拠 | 分からないまま残ること |
|---|---|---|---|
| 確定した予約が変わらないこと | [確定した予約は、変わらない。](../予約の業務知識.md#常に成り立つ条件) | 変える操作が一つも無い | 無い |
"""
PENDING = "- **モデル**：まだ検証していない。\n"
RUNS = "run bookedTest = init\nrun bothReadLastTest = init\nval withinCapacity = true\n"
NOTE = "// 予約の業務知識「常に成り立つ条件」：予約の合計は、定員以下である。\n"
MODEL = NOTE + RUNS
MUTANT = RUNS + "  action stepAsRead = step\n  action stepTwice = step\n  action stepBy(r: bool): bool = step\n"


class FormalVerificationTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        self.write("業務領域/1_予約/予約の業務知識.md", KNOWLEDGE)
        self.write("業務領域/1_予約/予約の永続化.md", PERSISTENCE)
        self.write(f"{PLACE}/定員.qnt", MODEL)
        self.write(f"{PLACE}/定員_直す前.qnt", MUTANT)
        self.write(RECORD, RECORDED)

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def expect(self, status, message="", root=None):
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(root or self.root)], capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr)
        self.assertIn(message, result.stderr)

    def expect_changed(self, name, original, old, new, message):
        """一か所を壊すと落ち、戻すと通ることを確かめる。"""
        self.assertIn(old, original)
        self.write(name, original.replace(old, new, 1))
        self.expect(1, message)
        self.write(name, original)

    def expect_record(self, old, new, message):
        self.expect_changed(RECORD, RECORDED, old, new, message)

    def planned(self):
        """動かす前の記録。モデルより下の欄と、コマンドと、条件の表が無い。"""
        head, rest = RECORDED.split("- **モデル**：")
        return head.replace("**条件**：3件。見つかった1件、ほかの条件か前提が防ぐ1件、未確認1件。\n\n", "") + PENDING + "\n## " + rest.split("\n## ", 1)[1]

    def test_written_documents_are_accepted(self):
        self.expect(0)

    def test_bundled_examples_are_accepted(self):
        self.assertTrue(list(EXAMPLES.rglob("検証の記録.md")))
        self.expect(0, root=EXAMPLES)

    def test_untouched_template_is_rejected(self):
        self.write(RECORD, TEMPLATE.read_text(encoding="utf-8"))
        self.expect(1, "が書かれていない")

    def test_verification_part_of_the_template_is_the_shared_one(self):
        """判断する人が読む部分の後は、技術設計と共通の形である。"""
        shared = SHARED_TEMPLATE.read_text(encoding="utf-8")
        self.assertTrue(TEMPLATE.read_text(encoding="utf-8").endswith(shared[shared.index("## <困ることが起こりうる場面>"):]))

    def test_overlap_without_a_scenario_is_still_listed(self):
        """BDD にしない重なりの行も、検証するかしないかから漏れない。"""
        name = "業務領域/1_予約/予約の永続化.md"
        row = "| 受付を止めているか | 確定の時点で見直す | {} |\n"
        missing = "検証するとも、しないとも書かれていないものがある: 予約の永続化.md の「受付を止めているか」"
        link = "、[{}](../予約の永続化.md#操作の競合)\n"
        field = next(line for line in RECORDED.splitlines(True) if line.startswith("- **確かめる決まり**："))
        for cell in ("—", ""):
            with self.subTest(cell=cell):
                self.write(name, PERSISTENCE + row.format(cell))
                self.write(RECORD, RECORDED)
                self.expect(1, missing)
                self.write(RECORD, RECORDED.replace(field, field.rstrip("\n") + link.format("操作の競合")))
                self.expect(1, missing)
                self.write(RECORD, RECORDED.replace(field, field.rstrip("\n") + link.format("受付を止めているか")))
                self.expect(0)
        self.write(name, PERSISTENCE + row.format("未決"))
        self.write(RECORD, RECORDED)
        self.expect(0)

    def test_model_needs_a_record(self):
        for name in ("業務領域/2_返金/形式検証/返金.als", "業務連携/形式検証/行き違い/core.qnt"):
            with self.subTest(name):
                model = self.write(name, "")
                self.expect(1, "形式モデルか資料があるのに")
                model.unlink()
        (self.root / RECORD).unlink()
        self.expect(1, "検証の記録.md が無い")

    def test_other_documents_are_rejected(self):
        for name in ("予約の形式検証.md", "定員の部品/予約の集合.md"):
            with self.subTest(name):
                document = self.write(f"{PLACE}/{name}", "# 予約\n")
                self.expect(1, "検証の記録.md だけである")
                document.unlink()
        self.expect(0)

    def test_split_model_uses_the_record_of_its_directory(self):
        self.write(f"{PLACE}/定員の部品/core.qnt", "")
        self.expect(0)

    def test_planned_record_is_accepted(self):
        """動かす前は、モデルのファイルが無くてもよい。書いたモデルがあれば、記録に挙げる。"""
        for path in (self.root / PLACE).iterdir():
            path.unlink()
        self.write(RECORD, self.planned())
        self.expect(0)
        self.write(f"{PLACE}/定員.qnt", RUNS)
        self.expect(1, "どの検証にも挙がっていないモデルがある: 定員.qnt")
        self.write(RECORD, self.planned().replace("まだ検証していない。", "まだ検証していない。`定員.qnt`"))
        self.expect(0)
        self.write(RECORD, self.planned().replace("まだ検証していない。", "まだ検証していない。`残り.qnt`"))
        self.expect(1, "挙げるモデルが無い: 残り.qnt")

    def test_every_field_of_the_record_is_required(self):
        for line in RECORDED.split("## 二人が同時に予約する", 1)[1].splitlines():
            if not line.startswith("- **"):
                continue
            name = line[4:].split("**")[0]
            with self.subTest(name):
                self.expect_record(line + "\n", "", f"「{name}」の欄が無い")
                for blank in ("", "—", "<後で書く>", "<!-- 後で書く -->"):
                    self.expect_record(line, f"- **{name}**：{blank}", f"「{name}」が書かれていない")

    def test_a_verification_is_named_by_its_scene(self):
        heading = "## 二人が同時に予約する"
        self.expect_record(heading, "## <困ることが起こりうる場面>", "場面の名前でない")
        self.expect_record(heading, "## 検証1", "場面の名前でない")
        self.expect_record(heading, "## 検証1　二人が同時に予約する", "場面の名前でない")

    def test_every_rule_must_be_linked(self):
        for link, name in (
            ("[予約の合計は、定員以下である。](../予約の業務知識.md#常に成り立つ条件)", "予約の合計は、定員以下である。"),
            ("[BDD-BOOKING-001](../予約の永続化.md#bdd-booking-001-二人が同時に予約しても定員を超えない)", "BDD-BOOKING-001"),
            ("[確定した予約は、変わらない。](../予約の業務知識.md#常に成り立つ条件)", "確定した予約は、変わらない。"),
        ):
            with self.subTest(name):
                self.expect_record(link, name, f"「{name}」")

    def test_rules_between_domains_must_be_linked(self):
        source = "業務連携/取消の業務連携.md"
        for name, text in (("定員.qnt", MODEL), ("定員_直す前.qnt", MUTANT)):
            self.write(f"業務連携/形式検証/{name}", text)
        record = "業務連携/形式検証/検証の記録.md"
        field = "- **確かめる決まり**："
        for body, name, fragment, sentence in (
            ("- **片方だけが残らない。** 残ると困る。\n", "片方だけが残らない。", "常に成り立つ条件", "片方だけが残らない。"),
            ("**片方だけが残らない。** 残ると困る。\n", "片方だけが残らない。", "常に成り立つ条件", "片方だけが残らない。"),
            ("次が成り立つ。\n\n### 許さない組み合わせ\n\n**片方だけは無い。**\n", "許さない組み合わせ", "許さない組み合わせ", "片方だけは無い。"),
        ):
            with self.subTest(body):
                self.write(source, f"# 取消\n\n## 常に成り立つ条件\n\n{body}")
                self.write(record, RECORDED)
                self.expect(1, f"取消の業務連携.md の「{name}」")
                self.write(record, RECORDED.replace(field, f"{field}[{name}](../取消の業務連携.md#{fragment})、", 1))
                self.expect(1, f"そのまま書かれていない: {sentence}")
                self.write("業務連携/形式検証/定員.qnt", f"// 取消の業務連携「常に成り立つ条件」：{sentence}\n" + MODEL)
                self.expect(0)
                self.write("業務連携/形式検証/定員.qnt", MODEL)

    def test_rules_that_cannot_be_read_are_reported(self):
        """節の名前か項目の書き方が違っても、候補が無いとはみなさない。"""
        for source in ("業務領域/1_予約/予約の業務知識.md", "業務領域/1_予約/予約の業務連携.md"):
            before = (self.root / source).read_text(encoding="utf-8") if (self.root / source).exists() else None
            for body in ("", "## 別の名前\n\n- **変わらない。**\n", "## 常に成り立つ条件\n\n変わらない。\n", "## 常に成り立つ条件\n\n### 変わらないこと\n\n変わらない。\n"):
                with self.subTest(source=source, body=body):
                    self.write(source, "# 題\n\n" + body)
                    self.expect(1, "太字で始まる")
            self.write(source, "# 題\n\n## 常に成り立つ条件\n\n該当なし。変わるものが無い。\n")
            self.expect(0)
            if before:
                self.write(source, before)

    def test_record_and_models_must_agree(self):
        self.expect_record("`定員.qnt`、", "`残り.qnt`、", "挙げるモデルが無い: 残り.qnt")
        self.expect_record("`定員.qnt`、", "", "どの検証にも挙がっていないモデルがある: 定員.qnt")
        self.expect_record("`定員.qnt`、条件を外したものは `定員_直す前.qnt`", "作った", "モデルのファイル名が無い")
        self.expect_record("：Quint。", "：Alloy。", "選んだ道具でないモデル")
        self.expect_record("：Quint。", "：手計算。", "Alloy でも Quint でもない")
        self.expect_record("（`withinCapacity`）", "", "「違反とみなすこと」に、実行例か性質の名前が無い")
        self.expect_record("`bookedTest`", "確かめた", "「正常に終わった例」に、実行例か性質の名前が無い")
        self.expect_record("`bothReadLastTest`", "`bothRead`", "モデルに無い: bothRead")

    def test_commands_must_run_what_exists(self):
        command = 'quint verify "定員.qnt" --backend=tlc --invariants withinCapacity\n'
        self.expect_record(command, "", "もう一度動かすコマンドが無い")
        self.expect_record(command, command.replace("定員", "残り"), "コマンドが使うモデルが無い: 残り.qnt")
        self.expect_record(command, command.replace("withinCapacity", "withinLimit"), "モデルに無い: withinLimit")

    def test_every_condition_needs_its_evidence(self):
        self.expect_record("| `stepAsRead` |", "| ― |", "外したモデルの名前が無い")
        self.expect_record("| `stepAsRead` |", "| `stepRead` |", "モデルに無い: stepRead")
        self.expect_record("| `withinCapacity` |", "| ― |", "落ちた性質の名前が無い")
        self.expect_record("二人とも残り1を読み、二人とも確定した", "―", "外すと起きたことが無い")
        for old, new in (("| 見つかった |", "|  |"), ("| 見つかった |", "| 違反なし |"), ("防ぐ：数え直しが断る", "防ぐ"), ("未確認：変える操作をモデルに入れていない", "未確認：<理由>")):
            self.expect_record(old, new, "のどれでもない")
        self.expect_record("| 条件 | 外したモデル |", "| 決まり | 外したモデル |", "外した条件の表が一つだけあり")

    def test_verification_without_a_violation_says_it_is_unconfirmed(self):
        """違反が一件も出なかった検証は、未確認と書けば受け付け、ほかの条件が防いだとだけ書けば断る。"""
        found = "| 確定する時に数え直す | `stepAsRead` | `withinCapacity` | 二人とも残り1を読み、二人とも確定した | 見つかった |"
        prevented = "| 確定する時に数え直す | `stepAsRead` | ― | ― | ほかの条件か前提が防ぐ：席の一意制約が断る |"
        unknown = "| 前提：定員は変わらない | ― | ― | ― | 未確認：変える操作をモデルに入れていない |\n"
        self.assertIn(unknown, RECORDED)
        honest = RECORDED.replace(found, prevented).replace("見つかった1件、ほかの条件か前提が防ぐ1件", "見つかった0件、ほかの条件か前提が防ぐ2件")
        self.write(RECORD, honest)
        self.expect(0)
        self.write(RECORD, honest.replace(unknown, "").replace("3件。見つかった0件", "2件。見つかった0件").replace("未確認1件", "未確認0件"))
        self.expect(1, "「見つかった」の条件も「未確認」の条件も無い")

    def test_condition_that_changes_nothing_is_recorded_and_counted(self):
        counts = "未確認1件。"
        for result in ("どの外し方でも結果が変わらない", "起こりうることが同じ"):
            changed = RECORDED.replace("ほかの条件か前提が防ぐ：数え直しが断る", f"{result}：店長が残すかを決める")
            self.write(RECORD, changed)
            self.expect(1, "件数が、表の 3件")
            useless = int(result.startswith("どの"))
            counted = changed.replace("防ぐ1件、" + counts, f"防ぐ0件、未確認1件、どの外し方でも結果が変わらない{useless}件、起こりうることが同じ{1 - useless}件。")
            self.write(RECORD, counted)
            self.expect(0)
            self.expect_changed(RECORD, counted, f"{result}：店長が残すかを決める", result, "のどれでもない")
            self.expect_changed(RECORD, counted, "`stepTwice`", "―", "外したモデルの名前が無い")

    def test_condition_left_out_of_the_record_is_reported(self):
        self.expect_changed(f"{PLACE}/定員_直す前.qnt", MUTANT, "stepTwice", "stepThrice", "定員_直す前.qnt の stepThrice が、記録に無い")
        self.expect_record("見つかった1件", "見つかった2件", "件数が、表の 3件")
        self.expect_record("**条件**：3件。見つかった1件、ほかの条件か前提が防ぐ1件、未確認1件。\n", "", "件数が、表の 3件")

    def test_unchecked_table_is_required(self):
        head, table = RECORDED.split("## 未検証の範囲\n\n")
        rule = "[確定した予約は、変わらない。](../予約の業務知識.md#常に成り立つ条件)"
        linked = head.replace("**確かめる決まり**：", f"**確かめる決まり**：{rule}、")
        self.expect_record("## 未検証の範囲\n", "", "「未検証の範囲」の節が無い")
        self.write(f"{PLACE}/定員.qnt", MODEL + "// 確定した予約は、変わらない。\n")
        for column in ("確定した予約が変わらないこと", rule, "変える操作が一つも無い"):
            self.expect_record(f"| {column} |", "| ― |", "が書かれていない")
        for body, status in (("該当なし。すべての決まりを検証する。\n", 0), ("", 1), ("該当なし。\n", 1), ("該当なし。<理由>\n", 1)):
            with self.subTest(body):
                self.write(RECORD, linked + "## 未検証の範囲\n\n" + body)
                self.expect(status, "" if status == 0 else "の一行も無い")

    def test_front_sections_are_required_in_order(self):
        front, rest = RECORDED.split("## 二人が同時に予約する", 1)
        sections = re.split(r"(?m)^(?=## )", front)
        self.assertEqual(len(sections), 6)
        for section in sections[1:]:
            title = section.splitlines()[0][3:]
            with self.subTest(title):
                self.expect_record(section, "", "の節が、この順に一つずつ無い")
                message = "の一行も無い" if title in ("前提", "残存リスク") else "書かれていない"
                for body in ("", "該当なし。<理由>\n\n"):
                    self.expect_record(section, f"## {title}\n\n{body}", message)
        for text in ("".join([sections[0], sections[2], sections[1], *sections[3:]]), front + sections[2]):
            self.write(RECORD, text + "## 二人が同時に予約する" + rest)
            self.expect(1, "の節が、この順に一つずつ無い")

    def test_unneeded_front_sections_give_a_reason(self):
        text = RECORDED
        for title, following in (("前提", "残存リスク"), ("残存リスク", "扱わなかったこと"), ("扱わなかったこと", "検証の実行方法")):
            head, rest = text.split(f"## {title}\n", 1)
            text = f"{head}## {title}\n\n該当なし。定員だけで決まる。\n\n## {following}\n" + rest.split(f"## {following}\n", 1)[1]
        self.write(RECORD, text)
        self.expect(0)

    def test_front_tables_have_no_blank_cell(self):
        for cell in ("二人を同時に確定させる", "作る人が、公開の前に", "座れない人が出る", "返金する", "当日の朝の点検"):
            for blank in ("―", "<後で書く>"):
                with self.subTest(cell=cell, blank=blank):
                    self.expect_record(f"| {cell} |", f"| {blank} |", "が書かれていない")
        self.expect_record("| 何で気づくか |", "| 備考 |", "の表が一つだけあり")

    def test_conclusion_links_every_verification(self):
        self.expect_record("[二人が同時に予約する](#二人が同時に予約する)", "二人が同時に予約する", "リンクされていない検証がある: 二人が同時に予約する")
        self.expect_record("(#二人が同時に予約する)", "(#一人が予約する)", "リンクされていない検証がある: 二人が同時に予約する")

    def test_front_is_written_without_models_and_formulas(self):
        for word in ("`withinCapacity`", "定員.qnt", "∀", "残り(k)", "残り′"):
            with self.subTest(word):
                self.expect_record("数え直してから残すまで割り込まない", f"割り込まない（{word}）", "判断する人が読む部分に")
        self.expect_record("- **席の場所**：数だけで決まる。", "- **席の場所**：数だけで決まる。\n\n```text\n合計 ≤ 定員\n```", "判断する人が読む部分に")

    def test_rule_is_copied_into_the_notes_of_its_model(self):
        """決まりの文が変わると、モデルを見直すまで落ちる。注釈の外と、条件を外したモデルに書いても通らない。"""
        name, message = f"{PLACE}/定員.qnt", "そのまま書かれていない: 予約の合計は、定員以下である。"
        self.expect_changed(name, MODEL, "定員以下である", "定員より少ない", message)
        self.expect_changed(name, MODEL, NOTE, 'val rule = "// 予約の合計は、定員以下である。"\n', message)
        self.write(f"{PLACE}/定員_直す前.qnt", NOTE + MUTANT)
        self.expect_changed(name, MODEL, NOTE, "", message)
        for note in ("/* 予約の合計は、\n   定員以下である。 */\n", "// 予約の合計は、\n// 定員以下である。\n", "val a = 1  // 予約の合計は、定員以下である。\n"):
            with self.subTest(note):
                self.write(name, note + RUNS)
                self.expect(0)
        self.write("業務領域/1_予約/予約の業務知識.md", KNOWLEDGE.replace("定員以下である。", "定員と同じか少ない。"))
        self.write(RECORD, RECORDED.replace("定員以下である。]", "定員と同じか少ない。]"))
        self.expect(1, "そのまま書かれていない: 予約の合計は、定員と同じか少ない。")

    def test_nothing_to_check_is_not_accepted(self):
        empty = self.root / "空"
        empty.mkdir()
        self.expect(1, "形式モデルも、形式検証の資料も無い", empty)
        self.expect(2, "ディレクトリが無い", self.root / "無い")


    def test_omission_needs_who_accepted_what(self):
        reason, accepted = "変える操作が一つも無い | 無い", "省いた：槙野が2026年11月2日に引き受けた。件数が少ない。 | 席が一つ余る"
        self.assertIn(reason, RECORDED)
        self.write(RECORD, RECORDED.replace(reason, accepted))
        self.expect(0)
        self.expect_record(reason, "省いた：件数が少ない | 席が一つ余る", "省いた根拠が")
        self.expect_record(reason, accepted.replace("席が一つ余る", "無い"), "引き受けた損が書かれていない")

    def test_record_without_verifications_explains_every_rule(self):
        """検証が一つも無い記録は、どの候補にも、順序でも組み合わせでも変わらない理由か、引き受けた人があれば通る。"""
        links = RECORDED.split("- **確かめる決まり**：", 1)[1].split("\n", 1)[0]
        head, table = "# 予約の検証の記録\n", RECORDED.split("## 未検証の範囲", 1)[1]
        row = f"| 重なり | {links} | REASON | 席が無い人が来場する |\n"
        for name in (f"{PLACE}/定員.qnt", f"{PLACE}/定員_直す前.qnt"):
            (self.root / name).unlink()
        self.assertIn("変える操作が一つも無い", table)
        accepted, excluded = "省いた：槙野が2026年11月2日に引き受けた。件数が少ない。", "順序でも組み合わせでも変わらない：定員を読むだけで、変える操作が一つも無い。"
        for first, second, status, message in (
            (excluded, excluded, 0, ""), (excluded, accepted, 0, ""), (accepted, accepted, 0, ""),
            (excluded, "手間が損失に見合わない", 1, "の節が無い"), (excluded, "順序は二つだけで、例で書き尽くせる", 1, "の節が無い"), (excluded, "BDD で足りる", 1, "の節が無い"), ("変える操作が一つも無い", accepted, 1, "の節が無い"),
            (excluded, "順序でも組み合わせでも変わらない", 1, "の節が無い"), (excluded, "順序でも組み合わせでも変わらない：", 1, "の節が無い"),
            (excluded, "順序でも組み合わせでも変わらない：<理由>", 1, "書かれていない"), (excluded, "省いた：件数が少ない", 1, "省いた根拠が"),
        ):
            with self.subTest(first=first, second=second):
                loss = "席が一つ余る" if first == accepted else "無い"
                rows = table.replace("変える操作が一つも無い | 無い", f"{first} | {loss}") + row.replace("REASON", second)
                self.write(RECORD, head + "\n## 未検証の範囲" + rows)
                self.expect(status, message)
        self.write(RECORD, head + "\n## 未検証の範囲" + table.replace("変える操作が一つも無い", excluded))
        self.expect(1, "検証するとも、しないとも書かれていないものがある")
        (self.root / RECORD).unlink()
        self.expect(1)


class SmallExampleTest(unittest.TestCase):
    """配布する小さな見本が、記録に書いたとおりの結果を返すことを確かめる。"""

    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        self.place = self.root / "形式検証"
        shutil.copytree(SMALL, self.place)

    def test_record_covers_every_rule_of_the_sources(self):
        # 業務知識と永続化は別の入口の見本なので、同じディレクトリに集めて検査する。
        record = self.place / "検証の記録.md"
        text = record.read_text(encoding="utf-8")
        for skill, name in SMALL_SOURCES.items():
            shutil.copy(SKILL.parent / skill / "assets/examples" / name, self.root)
            link = f"../../../{skill}/assets/examples/"
            self.assertIn(link, text)
            text = text.replace(link, "../")
        record.write_text(text, encoding="utf-8")
        result = subprocess.run([sys.executable, "-I", str(CHECK), "check", str(self.root)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("alloy") and shutil.which("java"), "alloy と java が無いので、見本のモデルを動かさない")
    def test_alloy_example_gives_the_recorded_results(self):
        # expect と違う結果があれば、道具が 0 以外で終わる。
        model = (self.place / "日額の適用.als").read_text(encoding="utf-8")
        commands = re.findall(r"^(?:check|run) \w+", model, re.MULTILINE)
        self.assertEqual(len(re.findall(r"expect [01]$", model, re.MULTILINE)), len(commands))
        result = subprocess.run(["alloy", "exec", "-f", "-t", "none", "-o", str(self.root / "out"), "日額の適用.als"], cwd=self.place, capture_output=True, text=True)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        self.assertEqual(len(re.findall(r"^\d+\. (?:check|run) .*SAT\s*$", output, re.MULTILINE)), len(commands), output)

        # 返す答えか残る日額を誤らせると、asDecided に違反が出る。
        for rule, wrong in [
            ("implies gt[r.from, Today] or", "implies gt[r.from, Today] and r.from != Today.next or"),
            ("Registered - from.(r.from)", "{ s: Registered | lte[s.from, Today] }"),
        ]:
            with self.subTest(wrong=wrong):
                self.assertEqual(model.count(rule), 1)
                (self.root / "wrong.als").write_text(model.replace(rule, wrong), encoding="utf-8")
                result = subprocess.run(["alloy", "exec", "-f", "-t", "none", "-o", str(self.root / "out"), "wrong.als"], cwd=self.root, capture_output=True, text=True)
                self.assertRegex(result.stdout + result.stderr, r"check asDecided .*SAT expects=0")
                self.assertNotEqual(result.returncode, 0)

    @unittest.skipUnless(shutil.which("quint") and shutil.which("java"), "quint と java が無いので、見本のモデルを動かさない")
    def test_quint_example_gives_the_recorded_results(self):
        name = "同じ棚への預け入れ.qnt"
        result = subprocess.run(["quint", "test", name], cwd=self.place, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("4 passing", result.stdout)

        model = (self.place / name).read_text(encoding="utf-8")

        def verify(check):
            invariant, violated, rule, wrong, *options = check
            # 並べて動かしても、ほかの quint と同じ port を取り合わないようにする。
            with socket.socket() as free:
                free.bind(("127.0.0.1", 0))
                port = free.getsockname()[1]
            command = ["quint", "verify", name, "--backend=tlc", f"--server-endpoint=localhost:{port}", "--invariant", invariant, *options]
            with tempfile.TemporaryDirectory() as work:
                self.assertIn(rule, model)
                (Path(work) / name).write_text(model.replace(rule, wrong), encoding="utf-8")
                done = subprocess.run(command, cwd=work, capture_output=True, text=True)
            output = done.stdout + done.stderr
            self.assertIn("[violation]" if violated else "[ok] No violation found", output, invariant)
            self.assertEqual(done.returncode, int(violated), output)

        checks = [("asDecided", False, "", "")]
        checks += [(off, True, "", "") for off in ("offRecheckShelf", "offFreeOnReturn", "offCheckRequest", "offRecheckKept")]
        # 確かめ直すことと残すことを分けると、違反が出る。分けなければ出ないことは、asDecided が確かめる。
        checks += [("splitKeep", True, "", "", "--step", "stepSplit")]
        # 係に返す答えを誤らせると、asDecided に違反が出る。
        checks += [
            ("asDecided", True, "== x.shelf)) Earlier else Refused", "== x.shelf)) Earlier else Earlier"),
            ("asDecided", True, "val again = keeping.get(x.id) == Returned({ shelf: shelfOf(x.id), day: x.day })", 'val again = not(isKept(x.id)) and shelfOf(x.id) != ""'),
        ]
        with ThreadPoolExecutor(2) as pool:
            list(pool.map(verify, checks))


if __name__ == "__main__":
    unittest.main()
