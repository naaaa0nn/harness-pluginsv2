#!/usr/bin/env python3
"""中身が変わったのに version が同じ plugin だけを、リリースの前に挙げることを確かめる。"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

TOOL = Path(__file__).resolve().parents[1] / "tools/check-version-bump.py"


class VersionBumpTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name).resolve()
        self.git("init", "-q", "-b", "main")
        self.publish({"one": "1.0.0", "two": "1.0.0"}, folder="foundations/")
        self.git("add", ".")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.invalid", "commit", "-qm", "base")
        self.git("rm", "-rq", "plugins")

    def git(self, *arguments):
        subprocess.run(["git", "-C", str(self.repo), *arguments], check=True, capture_output=True)

    def publish(self, versions, folder="product-development/", body="中身"):
        for runtime, path in (("claude", ".claude-plugin"), ("codex", ".agents/plugins")):
            entries = []
            for name, version in versions.items():
                source = f"./plugins/{folder}{name}"
                self.write(f"{source}/.{runtime}-plugin/plugin.json", json.dumps({"name": name, "version": version}))
                self.write(f"{source}/skills/work/SKILL.md", body)
                entries.append({"name": name, "version": version,
                                "source": source if runtime == "claude" else {"source": "local", "path": source}})
            self.write(f"{path}/marketplace.json", json.dumps({"name": "fixture", "plugins": entries}))

    def write(self, relative, text):
        path = self.repo / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def check(self, base="main"):
        return subprocess.run([sys.executable, str(TOOL), str(self.repo), "--base", base], capture_output=True, text=True)

    def test_moved_but_unchanged_plugins_pass(self):
        self.publish({"one": "1.0.0", "two": "1.0.0"})
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_only_changed_plugin_with_the_same_version_is_listed(self):
        self.publish({"one": "1.0.0", "two": "1.0.1", "new": "1.0.0"}, body="変えた中身")
        result = self.check()
        self.assertEqual(result.returncode, 1)
        self.assertIn("one 1.0.0", result.stderr)
        self.assertIn("skills/work/SKILL.md", result.stderr)
        self.assertNotIn("two", result.stderr)
        self.assertNotIn("new", result.stderr)

    def test_added_and_removed_files_are_changes(self):
        for change in ("added", "removed"):
            with self.subTest(change=change):
                self.publish({"one": "1.0.0", "two": "1.0.0"})
                target = self.repo / "plugins/product-development/one/skills/work"
                if change == "added":
                    (target / "added.md").write_text("足した資料")
                else:
                    (target / "added.md").unlink()
                    (target / "SKILL.md").unlink()
                result = self.check()
                self.assertEqual(result.returncode, 1)
                self.assertIn("one 1.0.0", result.stderr)

    def test_unknown_base_is_not_success(self):
        self.publish({"one": "1.0.0", "two": "1.0.0"})
        self.assertEqual(self.check("missing").returncode, 2)


if __name__ == "__main__":
    unittest.main()
