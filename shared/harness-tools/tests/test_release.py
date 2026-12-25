#!/usr/bin/env python3
"""片方の plugin をリリースするときに、ほかの version と配布物を保つ。"""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

TOOLS = Path(__file__).resolve().parents[1] / "tools"
CATALOGS = {"claude": ".claude-plugin/marketplace.json", "codex": ".agents/plugins/marketplace.json"}


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name).resolve()
        self.write(".agents/rules/plugin-categories.json", {"categories": ["structure"]})
        for runtime, catalog in CATALOGS.items():
            entries = []
            for name in ("one", "two"):
                path = f"./plugins/structure/{name}"
                self.write(f"{path}/.{runtime}-plugin/plugin.json", {"name": name, "version": "1.0.0"})
                source = path if runtime == "claude" else {"source": "local", "path": path}
                entries.append({"name": name, "version": "1.0.0", "source": source})
            self.write(catalog, {"name": "fixture", "plugins": entries})
            self.write(f"plugins/structure/one/internal/hook/.{runtime}-plugin/plugin.json",
                       {"name": "hook", "version": "9.1.0"})
        self.before = self.snapshot()

    def write(self, relative, data):
        path = self.repo / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data))

    def snapshot(self):
        return {path.relative_to(self.repo).as_posix(): path.read_bytes() for path in self.repo.rglob("*") if path.is_file()}

    def release(self, version, *flags):
        return subprocess.run(
            [sys.executable, str(TOOLS / "release.py"), "--repo", str(self.repo),
             "--plugin", "one", "--version", version, *flags],
            capture_output=True, text=True,
        )

    def test_only_selected_plugin_is_changed(self):
        plan = self.release("2.0.0")
        self.assertEqual(plan.returncode, 0, plan.stderr)
        self.assertEqual(self.snapshot(), self.before)
        result = self.release("2.0.0", "--apply")
        self.assertEqual(result.returncode, 0, result.stderr)
        after = self.snapshot()
        planned = set(json.loads(plan.stdout)["release"]["files"])
        self.assertEqual(set(after), set(self.before))
        self.assertEqual({file for file in after if after[file] != self.before[file]}, planned)
        for runtime, catalog in CATALOGS.items():
            before_items = json.loads(self.before[catalog])["plugins"]
            after_items = json.loads(after[catalog])["plugins"]
            self.assertEqual(after_items, [dict(before_items[0], version="2.0.0"), before_items[1]])
            manifest = json.loads(after[f"plugins/structure/one/.{runtime}-plugin/plugin.json"])
            self.assertEqual(manifest["version"], "2.0.0")

    def test_missing_manifest_leaves_other_files_untouched(self):
        (self.repo / "plugins/structure/one/.claude-plugin/plugin.json").unlink()
        before = self.snapshot()
        self.assertNotEqual(self.release("2.0.0", "--apply").returncode, 0)
        self.assertEqual(self.snapshot(), before)

    def test_rejects_invalid_or_nonincreasing_versions(self):
        for version in ("1.0.0-alpha..1", "1.0.0-.", "1.0.0-01", "1.0.0", "0.9.9"):
            with self.subTest(version=version):
                self.assertNotEqual(self.release(version, "--apply").returncode, 0)
        self.assertEqual(self.snapshot(), self.before)


if __name__ == "__main__":
    unittest.main()
