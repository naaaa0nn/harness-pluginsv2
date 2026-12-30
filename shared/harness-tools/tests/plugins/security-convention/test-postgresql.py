#!/usr/bin/env python3
"""PostgreSQL に接続せず、配布する検査の設定・判定・CLI を確かめる。"""

from contextlib import redirect_stdout
from copy import deepcopy
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[5]
SCRIPTS = (ROOT / "plugins/product-development/security-convention"
           / "skills/assess-security-controls/scripts")
sys.path.insert(0, str(SCRIPTS))

import check

POLICY = SCRIPTS / "policy.example.json"
DOCUMENTS = "sample_data.documents"


class PostgreSQLCheckTest(unittest.TestCase):
    def setUp(self):
        self.spec = check.load_policy(POLICY)

    def load_candidate(self, spec):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "policy.json"
            path.write_text(json.dumps(spec), encoding="utf-8")
            return check.load_policy(path)

    def catalog_report(self):
        expected = self.spec["rls_policy_reviews"][DOCUMENTS]["tenant_documents"]["fingerprint"]
        return {
            "server_major": 18,
            "coverage_complete": True,
            "declarations": self.spec,
            "inventory": {
                "schemas": ["sample_data"],
                "roles": [
                    {"name": role, "powers": []}
                    for role in [*self.spec["roles"].values(), *self.spec["login_roles"]]
                ],
                "tables": [
                    {"target": table, "forced": settings["mode"] == "required"}
                    for table, settings in self.spec["rls"].items()
                ],
                "policies": [{
                    "target": DOCUMENTS, "name": "tenant_documents", "command": "*",
                    "permissive": True, "roles": ["sample_app", "sample_reader"],
                    "using_true": False, "check_true": False, "using_subject": True,
                    "check_subject": True, "fingerprint": expected,
                }],
            },
            "catalog": {item: {"checked": 1, "violations": [], "unknown": []}
                        for item in check.CATALOG},
        }

    def run_check(self, *flags, policy=POLICY):
        output = io.StringIO()
        with redirect_stdout(output):
            code = check.main([str(policy), "--format", "json", *flags])
        result = json.loads(output.getvalue())
        self.assertEqual(code, result["exit_code"])
        return code, result

    def test_policy_accepts_example_and_keeps_legacy_rls_unconfirmed(self):
        spec = deepcopy(self.spec)
        spec["rls"] = [DOCUMENTS, "sample_data.events"]
        normalized = self.load_candidate(spec)
        self.assertEqual(normalized["rls"][DOCUMENTS], {"mode": "required", "reason": None})
        report = self.catalog_report()
        report["declarations"] = normalized
        results = {row["item"]: row for row in check.catalog_results(report)}
        self.assertIn(f"RLS の分類・理由が未宣言 {DOCUMENTS}", results["coverage"]["unknown"])
        self.assertEqual(check.exit_code(list(results.values())), 20)

    def test_both_search_path_policies(self):
        self.assertIsNone(self.spec["trusted_schema"])
        spec = {**self.spec, "trusted_schema": "sample_data", "trusted_writers": ["sample_migration"]}
        self.assertEqual(self.load_candidate(spec), spec)

    def test_policy_rejects_invalid_values_before_contacting_database(self):
        for field, value in [
            ("schemas", ["sample_data", "sample_data"]),
            ("access", {"other.documents": {"app": ["SELECT"]}}),
            ("hba_cidrs", ["invalid"]),
            ("trusted_schema", "outside"),
            ("trusted_writers", ["sample_migration"]),
            ("max_password_days", True),
            ("rls_policy_reviews", {DOCUMENTS: {"policy": {"reason": "合成", "fingerprint": "bad"}}}),
        ]:
            with self.subTest(field=field):
                spec = deepcopy(self.spec)
                spec[field] = value
                with self.assertRaises(ValueError):
                    self.load_candidate(spec)
        with tempfile.TemporaryDirectory() as directory, patch.object(check, "query") as query:
            policy = Path(directory) / "policy.json"
            policy.write_text('{"unexpected": "synthetic-diagnostic-marker"}', encoding="utf-8")
            code, result = self.run_check("--catalog-only", policy=policy)
            self.assertEqual(code, 20)
            self.assertNotIn("synthetic-diagnostic-marker", str(result))
            query.assert_not_called()

    def test_catalog_normal_and_failed(self):
        report = self.catalog_report()
        with patch.object(check, "query", return_value=report) as query:
            code, result = self.run_check("--catalog-only")
            self.assertEqual((code, result["status"]), (0, "合格"))
            self.assertEqual([row["item"] for row in result["items"]], list(check.CATALOG))
            query.assert_called_once_with("check.sql", self.spec)

        report["catalog"]["extensions"]["violations"] = ["sample_extra"]
        with patch.object(check, "query", return_value=report):
            code, result = self.run_check("--catalog-only")
        self.assertEqual((code, result["status"]), (10, "不合格"))
        self.assertEqual([row["item"] for row in result["items"] if row["violations"]], ["extensions"])

    def test_single_item_can_fail_and_be_incomplete(self):
        report = self.catalog_report()
        report["inventory"]["roles"][0]["powers"] = ["BYPASSRLS"]
        report["inventory"]["roles"].append({"name": "undeclared_reader", "powers": []})
        with patch.object(check, "query", return_value=report):
            code, result = self.run_check("--catalog-only")
        self.assertEqual((code, result["status"]), (20, "未確認"))
        role = next(row for row in result["items"] if row["item"] == "role-power")
        self.assertEqual(role["status"], "不合格")
        self.assertTrue(any("BYPASSRLS" in value for value in role["violations"]))
        self.assertTrue(any("undeclared_reader" in value for value in role["unknown"]))

        # The row's display status is 不合格 even when that very row is the only incomplete one.
        self.assertEqual(check.exit_code([role]), 20)
        output = io.StringIO()
        with redirect_stdout(output):
            self.assertEqual(check.print_results([role], 18, "table", "カタログ"), 20)
        self.assertIn("| 違反 | 未確認 |", output.getvalue())
        self.assertIn("BYPASSRLS", output.getvalue())
        self.assertIn("undeclared_reader", output.getvalue())

    def test_empty_and_exempt_are_distinct(self):
        evidence = {"checked": 0, "violations": [], "unknown": []}
        for observation, status, code in [
            (evidence, "未確認", 20),
            ({**evidence, "exempt": True}, "対象外", 0),
        ]:
            with self.subTest(status=status):
                row = check.item_result("rls-mode", observation)
                self.assertEqual(row["status"], status)
                self.assertEqual(check.exit_code([row]), code)
        self.assertEqual(check.exit_code([]), 20)

    def test_hba_preserves_catalog_violations_when_hba_cannot_be_read(self):
        report = self.catalog_report()
        report["catalog"]["public-db"]["violations"] = ["CONNECT/TEMPORARY"]
        with patch.object(check, "query", side_effect=[report, OSError("synthetic-diagnostic-marker")]):
            code, result = self.run_check("--hba")
        self.assertEqual(code, 20)
        self.assertEqual([row["item"] for row in result["items"] if row["violations"]], ["public-db"])
        self.assertEqual([row["item"] for row in result["items"] if row["unknown"]], list(check.HBA))
        self.assertNotIn("synthetic-diagnostic-marker", str(result))

    def test_hba_and_default_report_only_their_intended_scope(self):
        report = self.catalog_report()
        hba = {item: {"checked": 1, "violations": [], "unknown": []} for item in check.HBA}
        with patch.object(check, "query", side_effect=[report, hba]) as query:
            code, result = self.run_check("--hba")
        self.assertEqual(code, 0)
        self.assertEqual([row["item"] for row in result["items"]], [*check.CATALOG, *check.HBA])
        self.assertEqual([call.args[0] for call in query.call_args_list], ["check.sql", "check-hba.sql"])
        with patch.object(check, "query", return_value=report) as query:
            code, result = self.run_check()
        self.assertEqual(code, 20)
        self.assertEqual([row["item"] for row in result["items"] if row["unknown"]],
                         [*check.HBA, *check.EXTERNAL])
        query.assert_called_once_with("check.sql", self.spec)

    def test_broken_psql_is_unconfirmed_and_diagnostics_are_not_echoed(self):
        for outcome in [
            FileNotFoundError("synthetic-diagnostic-marker"),
            subprocess.TimeoutExpired("synthetic-diagnostic-marker", 15),
            subprocess.CompletedProcess([], 1, "", "synthetic-diagnostic-marker"),
            subprocess.CompletedProcess([], 0, '{"wrong_shape": true}'),
        ]:
            with self.subTest(outcome=type(outcome).__name__), patch.object(check.subprocess, "run") as run:
                if isinstance(outcome, Exception):
                    run.side_effect = outcome
                else:
                    run.return_value = outcome
                code, result = self.run_check("--catalog-only")
                self.assertEqual(code, 20)
                self.assertTrue(all(row["status"] == "未確認" for row in result["items"]))
                self.assertNotIn("synthetic-diagnostic-marker", str(result))
                self.assertEqual(run.call_args.kwargs["stderr"], subprocess.DEVNULL)
                self.assertTrue(run.call_args.kwargs["input"].startswith(
                    "BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;\n"
                ))
                self.assertTrue(run.call_args.kwargs["input"].endswith("ROLLBACK;\n"))

    def test_cli_rejects_invalid_arguments_without_echoing_input(self):
        result = subprocess.run(
            [sys.executable, str(SCRIPTS / "check.py"), "--synthetic-diagnostic-marker"],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 20)
        self.assertNotIn("synthetic-diagnostic-marker", result.stdout + result.stderr)


if __name__ == "__main__":
    print("Docker・psql を使う PostgreSQL の試験はこの入口では実行していない。", flush=True)
    unittest.main()
