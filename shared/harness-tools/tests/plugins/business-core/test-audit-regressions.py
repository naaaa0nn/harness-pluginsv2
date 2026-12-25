#!/usr/bin/env python3
"""同梱書式から読み取る BDD・表・資料参照を CLI で確かめる。"""

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[4]
# 見本は入口ごとの assets/examples が持つ。
def examples_of(package, skill):
    return ROOT / "plugins" / package / "skills" / skill / "assets" / "examples"
SCRIPTS = {
    "BK": ("business-core", "formulate-business-knowledge", "business_knowledge.py"),
    "CDM": ("business-core", "formulate-persistence", "immutable_model.py"),
    "QDM": ("user-experience", "formulate-query-model", "query_model.py"),
}


class AuditRegressions(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name).resolve()
        shutil.copytree(HERE / "fixtures", self.root / "fixtures")
        self.bk = self.root / "fixtures/business-knowledge/予約/business-knowledge.md"
        self.cdm = self.root / "fixtures/command-data-model/valid.md"
        self.qdm = self.root / "fixtures/query-data-model/valid.md"
        self.delivery = self.root / "fixtures/command-data-model/technical-only.md"

    def check(self, kind, *paths, status=0, diagnostic=None, detail=None, mode="check"):
        package, skill, script = SCRIPTS[kind]
        result = subprocess.run(
            [sys.executable, ROOT / "plugins" / package / "skills" / skill / "scripts" / script,
             mode, *paths],
            capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        records = [json.loads(line) for line in result.stdout.splitlines()]
        if diagnostic:
            self.assertTrue(
                any(diagnostic in record.get("path", "") for record in records),
                result.stdout,
            )
        if detail:
            self.assertTrue(any(detail in record.get("detail", "") for record in records), result.stdout)
        return records

    def mutate(self, path, old, new):
        before = path.read_text()
        self.assertIn(old, before)
        path.write_text(before.replace(old, new, 1))
        self.addCleanup(path.write_text, before)

    def test_bundled_examples_pass(self):
        for kind in ("CDM", "QDM"):
            package, skill, _ = SCRIPTS[kind]
            examples = sorted(x for x in examples_of(package, skill).rglob("*.md") if x.name != "README.md")
            self.assertTrue(examples, skill)
            for example in examples:
                with self.subTest(example=example):
                    records = self.check(kind, example)
                    self.assertEqual(records[-1]["problems"], 0, records)
                    # 別の配布物にある持ち主は名前で指すので照合できない。それ以外の未確認は、
                    # 同じ配布物の中のリンク切れなので落とす。
                    for record in records:
                        if "unverified" not in record or not isinstance(record["unverified"], str):
                            continue
                        self.assertIn("別の配布物", record.get("detail", ""), records)

    def test_step_contract(self):
        for kind, path in (("BK", self.bk), ("CDM", self.delivery), ("QDM", self.qdm)):
            original = path.read_text()
            start = original.index("Given:")
            end = original.index("\n```", start)
            steps = [line for line in original[start:end].splitlines() if line.startswith(("Given:", "When:", "Then:"))]
            for bad in (
                steps[1:],
                [steps[0], steps[2]],
                steps[:2],
                [steps[0], steps[1], "And: 別の要求", steps[2]],
                [steps[1], steps[0], steps[2]],
                [steps[0], steps[1], steps[2], steps[2]],
            ):
                with self.subTest(kind=kind, steps=bad):
                    path.write_text(original[:start] + "\n".join(bad) + original[end:])
                    try:
                        self.check(kind, path, status=1, diagnostic="Gherkin")
                    finally:
                        path.write_text(original)

    def test_step_contract_with_and(self):
        given, when, then = "Given: 会社「3003」が存在する", "When: 店長が店舗名を「中央店」にする", "Then: 店舗名は「中央店」である"
        accepted = (
            [given, "And: 店舗「61」が登録されている", when, then, "And: 店舗「62」の名前は変わらない"],
            [given, when, then, "And: 変更を拒む", "NOTE: Rule: 店舗名の決まり", "Reason: 名前が空である"],
        )
        rejected = (
            (["And: 店舗「61」が登録されている", when, then], "And で始めない"),
            ([given, then, when, then], "この順に書く"),
            ([given, when, "And: 店長が理由を書く", then], "When の後に And を置かない"),
            ([given, "Given: 店舗「61」が登録されている", when, then], "Given を続けて書かない"),
            ([given, when, then, "Then: 店舗「62」の名前は変わらない"], "Then を続けて書かない"),
            ([given, when, then, "NOTE: Rule: 店舗名の決まり", "And: 変更を拒む"], "注記の後にステップを置かない"),
            ([given, when, then, "And:"], "内容を伴う一行"),
        )
        for kind, path in (("BK", self.bk), ("CDM", self.delivery), ("QDM", self.qdm)):
            original = path.read_text()
            start = original.index("Given:")
            end = original.index("\n```", start)
            for steps in accepted:
                with self.subTest(kind=kind, steps=steps):
                    path.write_text(original[:start] + "\n".join(steps) + original[end:])
                    try:
                        self.check(kind, path)
                    finally:
                        path.write_text(original)
            for steps, detail in rejected:
                with self.subTest(kind=kind, steps=steps):
                    path.write_text(original[:start] + "\n".join(steps) + original[end:])
                    try:
                        self.check(kind, path, status=1, diagnostic="Gherkin", detail=detail)
                    finally:
                        path.write_text(original)

    def test_zero_and_duplicate_numbers(self):
        for kind, path, first, second in (
            ("CDM", self.delivery, "001", "002"),
            ("QDM", self.qdm, "001", "002"),
        ):
            original = path.read_text()
            for bad in ("000", "0" + first):
                with self.subTest(kind=kind, number=bad):
                    path.write_text(original.replace(f"BDD-ROOM-RESERVATION-{second}", f"BDD-ROOM-RESERVATION-{bad}"))
                    try:
                        self.check(kind, path, status=1, diagnostic=".line[")
                    finally:
                        path.write_text(original)

    def test_persistence_rejects_classification_with_series(self):
        self.check("CDM", self.delivery)
        self.mutate(
            self.delivery, "| 性質 | 論理テーブル | 保存表現 | 根拠 |",
            "| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |",
        )
        self.check("CDM", self.delivery, status=1, diagnostic=".classification")

    def test_persistence_rejects_ambiguous_given_source(self):
        header = "| 所与の読み取り元 | 読む事実 | 持ち主 |\n|---|---|---|\n"
        rows = (
            "| 営業日カレンダー | 営業日 | 範囲の外: [営業日](a.md) |\n"
            "| 営業日カレンダー | 営業日 | 範囲の外: [休日](b.md) |\n"
        )
        heading = "### [BDD-ROOM-RESERVATION-001]"
        self.mutate(self.delivery, heading, header + rows + "\n" + heading)
        self.check("CDM", self.delivery, status=1, diagnostic=".given_sources.")
        self.mutate(self.delivery, "| 営業日カレンダー | 営業日 | 範囲の外: [休日](b.md) |",
                    "| 休業日の告知 | 臨時休業日 | 範囲の外: [休日](b.md) |")
        self.check("CDM", self.delivery)

    def test_detail_needs_its_base_relationship_when_declared(self):
        relation = "| `reservation_base_events` | `reservation_cancelled_events` | 1対0か1 | 取消の事実 |\n"
        self.mutate(self.cdm, relation, "")
        self.mutate(self.cdm, '    reservation_base_events ||--o| reservation_cancelled_events : "取消の事実"\n', "")
        self.check("CDM", self.cdm, status=1, diagnostic=".base_events")
        self.mutate(self.cdm, "<!-- 保存規約: 基底イベント -->", "")
        self.check("CDM", self.cdm)

    def test_duplicate_given_source(self):
        header = "| 所与の読み取り元 | 読む事実 | 持ち主 |\n|---|---|---|\n"
        rows = (
            "| 拠点表 | 拠点 | 範囲の外: [A](a.md) |\n"
            "| 拠点表 | 拠点 | 範囲の外: [B](b.md) |\n"
        )
        self.mutate(self.qdm, "## 読み取りの根拠との対応", header + rows + "\n## 読み取りの根拠との対応")
        self.check("QDM", self.qdm, status=1, diagnostic=".given_sources.")

    def test_given_snapshot_requires_a_declared_source_and_readable_rows(self):
        declaration = (
            "| 所与の読み取り元 | 読む事実 | 持ち主 |\n|---|---|---|\n"
            "| 営業日カレンダー | 営業日 | 範囲の外: [営業日](calendar.md) |\n\n"
        )
        snapshot = "**所与:  営業日カレンダー**\n\n| 営業日 |\n|---|\n| 6月8日 |\n\n"
        for kind, path in (("CDM", self.delivery), ("QDM", self.qdm)):
            with self.subTest(kind=kind):
                original = path.read_text()
                with_snapshot = original.replace("**Before**\n\n", "**Before**\n\n" + snapshot, 1)
                self.assertNotEqual(original, with_snapshot)
                try:
                    path.write_text(with_snapshot)
                    self.check(kind, path, status=1, detail="所与の読み取り元の一覧に無い")

                    valid = declaration + with_snapshot
                    path.write_text(valid)
                    self.check(kind, path)

                    path.write_text(valid.replace("| 6月8日 |", "| 6月8日 | 余分な値 |", 1))
                    self.check(kind, path, status=1, detail="Before の表を読み取れない")

                    if kind == "CDM":
                        path.write_text(declaration + original.replace("**After**\n\n", "**After**\n\n" + snapshot, 1))
                        self.check(kind, path, status=1, diagnostic=".After.所与.")
                finally:
                    path.write_text(original)

    def test_query_result_requires_table_rows(self):
        self.mutate(self.qdm, "|---|---|\n| A | R-2 |\n| B | R-1 |\n", "")
        self.check("QDM", self.qdm, status=1, diagnostic=".取得結果")

    def test_query_rejects_a_result_without_columns(self):
        self.mutate(self.qdm, "| 会議室 | 予約 |\n|---|---|\n| A | R-2 |\n| B | R-1 |", "|\n|\n|")
        self.check("QDM", self.qdm, status=1, diagnostic=".取得結果")

    def test_query_allows_spacing_and_escaped_pipes_in_values(self):
        self.mutate(self.qdm, "| A | R-2 |", "|A|R-2\\|別名|")
        self.check("QDM", self.qdm)

    def test_query_rejects_a_second_result_table(self):
        self.mutate(self.qdm, "| B | R-1 |", "| B | R-1 |\n\n| 項目 |\n|---|\n| 二つ目 |")
        self.check("QDM", self.qdm, status=1, diagnostic=".取得結果")

    def test_query_requires_input_table(self):
        original = self.qdm.read_text()
        start = original.index("**`reservations`**")
        end = original.index("**取得結果**", start)
        self.qdm.write_text(original[:start] + original[end:])
        self.check("QDM", self.qdm, status=1, diagnostic=".Before")

    def test_persistence_requires_before(self):
        self.mutate(self.delivery, "**Before**", "")
        self.check("CDM", self.delivery, status=1, diagnostic=".Before")

    def test_persistence_requires_full_table(self):
        self.mutate(self.delivery, "source_id |", "another_column |")
        self.check("CDM", self.delivery, status=1, diagnostic=".delivery_requested_events")

    def test_persistence_compares_table_order(self):
        original = self.delivery.read_text()
        start = original.index("**`delivery_requested_events`**", original.index("**After**"))
        split = original.index("**`delivery_completed_events`**", start)
        end = original.index("\n###", split)
        self.delivery.write_text(original[:start] + original[split:end].rstrip() + "\n\n" + original[start:split] + original[end:])
        self.check("CDM", self.delivery, status=1, diagnostic=".After")

    def test_single_check_reports_missing_premise(self):
        subject = self.root / "fixtures/business-knowledge/入室/business-knowledge.md"
        missing = subject.parent.parent / "無い/business-knowledge.md"
        self.mutate(subject, "../予約/business-knowledge.md", "../無い/business-knowledge.md")
        records = self.check("BK", subject)
        self.assertEqual([record["unverified"] for record in records[:-1]], [str(missing)])
        self.assertEqual(records[-1]["unverified"], 1)

    def test_reporting_assertion_rejects_missing_or_wrong_diagnostics(self):
        expected = self.cdm.parent / "missing.md"
        summary = {"status": "ok", "unverified": 1}
        correct = {"unverified": str(expected), "detail": "資料が無い"}
        wrong = {"unverified": str(self.cdm), "detail": "別の資料"}
        for records, status in (
            ([correct, summary], 0),
            ([{"status": "ok", "unverified": 0}], 1),
            ([wrong, summary], 1),
            ([correct, correct, summary], 1),
            ([correct, {"status": "ok", "unverified": 0}], 1),
        ):
            with self.subTest(records=records):
                result = subprocess.run(
                    [sys.executable, HERE / "assert-unverified.py", expected],
                    input="\n".join(json.dumps(record) for record in records),
                    capture_output=True, text=True,
                )
                self.assertEqual(result.returncode, status, result.stderr)

    def test_query_source_id_must_exist_in_linked_document(self):
        p = self.qdm.parent / "journey.md"
        with p.open("a") as f:
            f.write("\n### [BDD-ROOM-RESERVATION-001] 予約の確認\n")
        self.mutate(self.qdm, "[予約の確認](journey.md#予約の確認)", "[BDD-ROOM-RESERVATION-009](journey.md)")
        self.check("QDM", self.qdm, status=1, diagnostic=".mapping.line", detail="BDD-ROOM-RESERVATION-009 が無い")
        self.mutate(self.qdm, "[BDD-ROOM-RESERVATION-009](journey.md)", "[BDD-ROOM-RESERVATION-0001](journey.md)")
        self.check("QDM", self.qdm)


    def test_persistence_does_not_read_a_mapping_table(self):
        table = "| 根拠 | この資料のBDD |\n|---|---|\n| BDD-ROOM-RESERVATION-001 | 何でもない |\n\n## BDD"
        self.mutate(self.cdm, "## BDD", table)
        self.check("CDM", self.cdm)

    def test_mapping_header_spacing(self):
        self.mutate(self.qdm, "| 読み取りの根拠 | この資料のBDD |", "|読み取りの根拠|この資料のBDD|")
        self.check("QDM", self.qdm)

    def test_mapping_checks_id_from_another_responsibility(self):
        (self.qdm.parent / "handoff.md").write_text("## [BDD-ROOM-RESERVATION-001] 受領する\n")
        self.mutate(self.qdm, "[指定日の予約](calculation.md#指定日の予約)", "[BDD-ROOM-RESERVATION-009](handoff.md)")
        self.check("QDM", self.qdm, status=1, diagnostic=".mapping.", detail="BDD-ROOM-RESERVATION-009 が無い")
        self.mutate(self.qdm, "BDD-ROOM-RESERVATION-009", "BDD-ROOM-RESERVATION-001")
        self.check("QDM", self.qdm)

    def test_mapping_reports_unreadable_bdd_source_as_unverified(self):
        self.mutate(self.qdm, "[指定日の予約](calculation.md#指定日の予約)", "[BDD-ROOM-RESERVATION-001](missing.md)")
        records = self.check("QDM", self.qdm)
        self.assertIn(str(self.qdm.parent / "missing.md"), [record.get("unverified") for record in records])

    def test_mapping_same_section_reached_by_two_local_paths(self):
        self.mutate(self.qdm, "[予約の確認](journey.md#予約の確認)", "[予約の確認](./calculation.md#指定日の予約)")
        self.check("QDM", self.qdm, status=1, diagnostic=".mapping.", detail="が二行ある")

    def test_mapping_source_id_requires_document(self):
        self.mutate(self.qdm, "[指定日の予約](calculation.md#指定日の予約)", "BDD-ROOM-RESERVATION-001")
        self.check("QDM", self.qdm, status=1, diagnostic=".mapping.line")

    def test_mapping_rejects_malformed_source_ids(self):
        (self.qdm.parent / "one.md").write_text("## [BDD-ROOM-RESERVATION-001] 成立する\n")
        original = self.qdm.read_text()
        for bad in ("BDD-ROOM-RESERVATION-000", "BDD-001", "BDD-ROOM-RESERVATION-01", "BDD-BK-001", "BDD-ROOM-RESERVATION-BK-001"):
            with self.subTest(identifier=bad):
                self.qdm.write_text(original.replace("[指定日の予約](calculation.md#指定日の予約)", f"[{bad}](one.md)", 1))
                try:
                    self.check("QDM", self.qdm, status=1, diagnostic=".mapping.line", detail="資料と有効な ID が必要")
                finally:
                    self.qdm.write_text(original)

    def test_mapping_same_number_with_different_digits_is_one_source(self):
        (self.qdm.parent / "one.md").write_text("## [BDD-ROOM-RESERVATION-001] 成立する\n")
        self.mutate(self.qdm, "[指定日の予約](calculation.md#指定日の予約)", "[BDD-ROOM-RESERVATION-001](one.md)")
        self.mutate(self.qdm, "[予約の確認](journey.md#予約の確認)", "[BDD-ROOM-RESERVATION-0001](one.md)")
        self.check("QDM", self.qdm, status=1, diagnostic=".mapping.", detail="根拠の BDD-ROOM-RESERVATION-0001 が二行ある")

    def test_mapping_rejects_an_old_id_in_own_column(self):
        self.mutate(self.qdm, "| BDD-ROOM-RESERVATION-001 |", "| BDD-QDM-001 |")
        self.check("QDM", self.qdm, status=1, diagnostic=".mapping.", detail="この資料のBDDの欄が許された形ではない")

    def test_mapping_same_id_in_two_documents(self):
        for name in ("one.md", "two.md"):
            (self.qdm.parent / name).write_text("## [BDD-ROOM-RESERVATION-001] 成立する\n")
        self.mutate(self.qdm, "[指定日の予約](calculation.md#指定日の予約)", "[BDD-ROOM-RESERVATION-001](one.md)")
        self.mutate(self.qdm, "[予約の確認](journey.md#予約の確認)", "[BDD-ROOM-RESERVATION-001](two.md)")
        self.check("QDM", self.qdm)

    def test_mapping_source_id_must_identify_one_heading(self):
        (self.qdm.parent / "one.md").write_text("## [BDD-ROOM-RESERVATION-001] 一件目\n## [BDD-ROOM-RESERVATION-0001] 二件目\n")
        self.mutate(self.qdm, "[指定日の予約](calculation.md#指定日の予約)", "[BDD-ROOM-RESERVATION-001](one.md)")
        self.check("QDM", self.qdm, status=1, diagnostic=".mapping.line", detail="BDD-ROOM-RESERVATION-001 が重複")

if __name__ == "__main__":
    unittest.main()
