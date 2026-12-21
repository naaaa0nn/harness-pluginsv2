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
PLUGIN = HERE.parents[5] / "plugins" / "discover" / "bdd-discovery-and-formulation"
SCRIPTS = {
    "BK": ("write-business-knowledge", "business_knowledge.py"),
    "CDM": ("write-persistence", "immutable_model.py"),
    "QDM": ("write-query-model", "query_model.py"),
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
        skill, script = SCRIPTS[kind]
        result = subprocess.run(
            [sys.executable, PLUGIN / "skills" / skill / "scripts" / script, mode, *paths],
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
            skill, _ = SCRIPTS[kind]
            examples = sorted((PLUGIN / "skills" / skill / "assets/examples").rglob("*.md"))
            self.assertTrue(examples, skill)
            for example in examples:
                with self.subTest(example=example):
                    records = self.check(kind, example)
                    self.assertEqual(records[-1]["unverified"], 0, records)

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
                    path.write_text(original.replace(f"BDD-{kind}-{second}", f"BDD-{kind}-{bad}"))
                    try:
                        self.check(kind, path, status=1, diagnostic=".line[")
                    finally:
                        path.write_text(original)

    def test_mapping_header_spacing(self):
        self.mutate(self.cdm, "| 根拠 | この資料のBDD |", "|根拠|この資料のBDD|")
        self.check("CDM", self.cdm)

    def test_persistence_checks_id_from_another_responsibility(self):
        (self.cdm.parent / "handoff.md").write_text("## [BDD-BC-001] 受領する\n")
        self.mutate(
            self.cdm, "[BDD-BK-001](../business-knowledge/予約/business-knowledge.md)",
            "[BDD-BC-009](handoff.md)",
        )
        self.check("CDM", self.cdm, status=1, diagnostic=".mapping.", detail="BDD-BC-009 が無い")
        self.mutate(self.cdm, "BDD-BC-009", "BDD-BC-001")
        self.check("CDM", self.cdm)

    def test_persistence_rejects_the_previous_mapping_header(self):
        self.mutate(self.cdm, "| 根拠 | この資料のBDD |", "| 業務知識のBDD | この資料のBDD |")
        self.check("CDM", self.cdm, status=1, diagnostic=".mapping")

    def test_persistence_rejects_classification_with_series(self):
        self.check("CDM", self.delivery)
        self.mutate(
            self.delivery, "| 性質 | 論理テーブル | 保存表現 | 根拠 |",
            "| 系列 | 性質 | 論理テーブル | 保存表現 | 根拠 |",
        )
        self.check("CDM", self.delivery, status=1, diagnostic=".classification")

    def test_persistence_reports_unreadable_bdd_source_as_unverified(self):
        self.mutate(
            self.cdm, "[BDD-BK-001](../business-knowledge/予約/business-knowledge.md)",
            "[BDD-BC-001](missing.md)",
        )
        records = self.check("CDM", self.cdm)
        self.assertEqual(records[0]["unverified"], str(self.cdm.parent / "missing.md"))
        self.assertEqual(records[-1]["unverified"], 1)

    def test_persistence_accepts_non_bdd_source(self):
        self.mutate(
            self.cdm, "[BDD-BK-001](../business-knowledge/予約/business-knowledge.md)",
            "[営業日の契約](contracts.md#営業日の定義)",
        )
        self.check("CDM", self.cdm)

    def test_same_section_reached_by_two_local_paths(self):
        for identifier, link in (
            ("BDD-BK-001", "contracts.md#営業日の定義"),
            ("BDD-BK-002", "./contracts.md#営業日の定義"),
        ):
            self.mutate(
                self.cdm, f"[{identifier}](../business-knowledge/予約/business-knowledge.md)",
                f"[契約]({link})",
            )
        self.check("CDM", self.cdm, status=1, diagnostic=".mapping.", detail="が二行ある")
        self.mutate(self.cdm, "./contracts.md#営業日の定義", "contracts.md#休日の決定")
        self.check("CDM", self.cdm)

    def test_persistence_rejects_ambiguous_given_source(self):
        header = "| 所与の読み取り元 | 読む事実 | 持ち主 |\n|---|---|---|\n"
        rows = (
            "| 営業日カレンダー | 営業日 | 範囲の外: [営業日](a.md) |\n"
            "| 営業日カレンダー | 営業日 | 範囲の外: [休日](b.md) |\n"
        )
        heading = "### [BDD-CDM-001]"
        self.mutate(self.delivery, heading, header + rows + "\n" + heading)
        self.check("CDM", self.delivery, status=1, diagnostic=".given_sources.")
        self.mutate(self.delivery, "| 営業日カレンダー | 営業日 | 範囲の外: [休日](b.md) |",
                    "| 休業日の告知 | 臨時休業日 | 範囲の外: [休日](b.md) |")
        self.check("CDM", self.delivery)

    def test_detail_needs_its_base_relationship_when_declared(self):
        relation = "| `reservation_base_events` | `reservation_cancelled_events` | 1対0か1 | 取消の事実 |\n"
        self.mutate(self.cdm, relation, "")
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
                    self.check(kind, path, status=1, detail="所与の読み取り元の表に無い")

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

    def test_source_id_requires_document(self):
        self.mutate(self.cdm, "[BDD-BK-001](../business-knowledge/予約/business-knowledge.md)", "BDD-BK-001")
        self.check("CDM", self.cdm, status=1, diagnostic=".mapping.line")

    def test_same_id_in_two_documents(self):
        for name in ("one.md", "two.md"):
            (self.cdm.parent / name).write_text("## [BDD-BK-001] 成立する\n")
        self.mutate(self.cdm, "[BDD-BK-001](../business-knowledge/予約/business-knowledge.md)", "[BDD-BK-001](one.md)")
        self.mutate(self.cdm, "[BDD-BK-002](../business-knowledge/予約/business-knowledge.md)", "[BDD-BK-001](two.md)")
        self.check("CDM", self.cdm)

    def test_query_source_id_must_exist_in_linked_document(self):
        p = self.qdm.parent / "journey.md"
        with p.open("a") as f:
            f.write("\n### [BDD-UJ-001] 予約の確認\n")
        self.mutate(self.qdm, "[予約の確認](journey.md#予約の確認)", "[BDD-UJ-009](journey.md)")
        self.check("QDM", self.qdm, status=1, diagnostic=".mapping.line", detail="BDD-UJ-009 が無い")
        self.mutate(self.qdm, "[BDD-UJ-009](journey.md)", "[BDD-UJ-0001](journey.md)")
        self.check("QDM", self.qdm)

    def test_source_id_must_identify_one_heading(self):
        (self.cdm.parent / "one.md").write_text(
            "## [BDD-BK-001] 一件目\n## [BDD-BK-0001] 二件目\n"
        )
        self.mutate(self.cdm, "[BDD-BK-001](../business-knowledge/予約/business-knowledge.md)", "[BDD-BK-001](one.md)")
        self.check("CDM", self.cdm, status=1, diagnostic=".mapping.line", detail="BDD-BK-001 が重複")

    def test_source_id_must_exist_in_linked_document(self):
        (self.cdm.parent / "one.md").write_text("## [BDD-BK-001] 成立する\n")
        self.mutate(self.cdm, "[BDD-BK-001](../business-knowledge/予約/business-knowledge.md)", "[BDD-BK-009](one.md)")
        self.mutate(self.cdm, "[BDD-BK-002](../business-knowledge/予約/business-knowledge.md)", "[BDD-BK-001](one.md)")
        self.check("CDM", self.cdm, status=1, diagnostic=".mapping.line", detail="BDD-BK-009 が無い")


if __name__ == "__main__":
    unittest.main()
