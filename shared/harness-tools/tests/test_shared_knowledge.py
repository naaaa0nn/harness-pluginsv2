#!/usr/bin/env python3
"""共通の知識が、設定に書いた plugin にだけ、同じ内容で入ることを検査する。"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(__file__).resolve().parents[1] / "tools/sync-shared-knowledge.py"
SHARED = "plugins/shared-knowledge"
ONE, TWO = "plugins/product-development/one", "plugins/foundations/two"


class SharedKnowledgeTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        for package in (ONE, TWO):
            for runtime in ("claude", "codex"):
                self.write(f"{package}/.{runtime}-plugin/plugin.json", json.dumps({"metadata": {"harness": {}}}))
        self.write(f"{SHARED}/topic/SKILL.md", "知識\n")
        self.write(f"{SHARED}/topic/references/詳細.md", "詳細\n")
        self.distribute({"topic": ["one"]})

    def write(self, path, content):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")

    def distribute(self, value):
        self.write(f"{SHARED}/distribution.json", json.dumps(value))

    def run_tool(self, *arguments, expected=None):
        result = subprocess.run([sys.executable, str(TOOL), str(self.root), *arguments], text=True, capture_output=True)
        self.assertEqual(result.returncode, 0 if expected is None else 1, result.stdout + result.stderr)
        if expected:
            self.assertIn(expected, result.stderr)

    def test_copies_only_to_declared_plugins(self):
        self.run_tool("--check", expected=f"{ONE}/internal/topic")
        self.assertFalse((self.root / f"{ONE}/internal").exists())
        self.run_tool()
        self.run_tool("--check")
        self.assertEqual((self.root / f"{ONE}/internal/topic/references/詳細.md").read_text(encoding="utf-8"), "詳細\n")
        self.assertFalse((self.root / f"{TWO}/internal").exists())
        for runtime in ("claude", "codex"):
            manifest = json.loads((self.root / f"{ONE}/.{runtime}-plugin/plugin.json").read_text())
            self.assertEqual(manifest["metadata"]["harness"]["internalPlugins"], {"topic": "./internal/topic"})

    def test_every_kind_of_drift_is_found_and_restored(self):
        for change in ("edit", "add", "remove"):
            with self.subTest(change=change):
                self.run_tool()
                target = self.root / f"{ONE}/internal/topic"
                if change == "edit":
                    (target / "SKILL.md").write_text("誤り\n", encoding="utf-8")
                elif change == "add":
                    (target / "余分.md").write_text("余分\n", encoding="utf-8")
                else:
                    (target / "references/詳細.md").unlink()
                self.run_tool("--check", expected=f"{ONE}/internal/topic")
                self.run_tool()
                self.run_tool("--check")

    def test_rejects_wrong_declarations(self):
        for value, expected in (
            ({}, "topic"), ({"topic": ["one"], "missing": ["one"]}, "missing"),
            ({"topic": []}, "一つ以上"), ({"topic": ["one", "one"]}, "重複"),
            ({"topic": ["three"]}, "three"), ({"topic": ["shared-knowledge"]}, "shared-knowledge"),
        ):
            with self.subTest(value=value):
                self.distribute(value)
                self.run_tool(expected=expected)

    def test_empty_distribution_is_not_success(self):
        for path in sorted((self.root / SHARED).rglob("*"), reverse=True):
            path.rmdir() if path.is_dir() else path.unlink()
        self.distribute({})
        self.run_tool("--check", expected="話題が無い")

    def test_plugin_is_found_only_directly_under_a_category(self):
        for place in ("plugins/three", "plugins/group/three"):
            self.write(f"{place}/.claude-plugin/plugin.json", "{}")
        self.distribute({"topic": ["three"]})
        self.run_tool("--check", expected="plugin が無い: three")

    def test_same_plugin_name_in_two_categories_is_rejected(self):
        self.write("plugins/foundations/one/README.md", "一\n")
        self.run_tool("--check", expected="同じ名前の plugin が二つある")

    def test_copy_left_in_undeclared_plugin_is_reported(self):
        self.run_tool()
        self.distribute({"topic": ["two"]})
        self.run_tool(expected="コピーがある")


if __name__ == "__main__":
    unittest.main()
