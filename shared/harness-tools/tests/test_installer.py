#!/usr/bin/env python3
"""導入失敗や要求と違う version を成功と判定しないことを確かめる。"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

TESTS = Path(__file__).resolve().parent
REPO = TESTS.parents[2]
CATALOGS = (".claude-plugin/marketplace.json", ".agents/plugins/marketplace.json")


class InstallerTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.repo = self.root / "repo"
        tools = self.repo / "shared/harness-tools/tools"
        tools.mkdir(parents=True)
        for name in ("install-plugins.py", "plugin_catalog.py"):
            shutil.copy2(REPO / "shared/harness-tools/tools" / name, tools / name)
        shutil.copy2(REPO / "install-plugins.sh", self.repo / "install-plugins.sh")
        bin_dir = self.root / "bin"
        bin_dir.mkdir()
        self.env = dict(os.environ, PATH=f"{bin_dir}{os.pathsep}{os.environ['PATH']}")
        for runtime, variable in (("claude", "CLAUDE_CONFIG_DIR"), ("codex", "CODEX_HOME")):
            (bin_dir / runtime).symlink_to(TESTS / "fixtures/stub_plugin_cli.py")
            settings = self.root / runtime
            settings.mkdir()
            self.env[variable] = str(settings)
        self.write_catalogs(self.repo)

    def write_catalogs(self, root, version="1.2.3"):
        for path in CATALOGS:
            runtime = "codex" if path.startswith(".agents") else "claude"
            entries = []
            for name in ("one", "two"):
                source = f"./plugins/foundations/{name}"
                manifest = root / source / f".{runtime}-plugin/plugin.json"
                manifest.parent.mkdir(parents=True, exist_ok=True)
                manifest.write_text(json.dumps({"name": name, "version": version}))
                if runtime == "codex":
                    source = {"source": "local", "path": source}
                entries.append({"name": name, "version": version, "source": source})
            target = root / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(json.dumps({"name": "fixture", "plugins": entries}))

    def install(self, *args, local=True, fault="", marketplace=None):
        env = dict(self.env, FIXTURE_SOURCE="local" if local else "github",
                   FIXTURE_MARKETPLACE=str(marketplace or self.repo), FIXTURE_FAULT=fault)
        flags = ["--local"] if local else []
        return subprocess.run(["bash", self.repo / "install-plugins.sh", *flags, *args],
                              cwd=self.root, env=env, capture_output=True, text=True)

    def installed(self, runtime):
        data = json.loads((self.root / runtime / "fixture-state.json").read_text())
        return data["installed"]

    def test_individual_install_and_update_for_both(self):
        result = self.install("--plugin", "one")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.count("one@fixture 1.2.3 を確認"), 2)
        self.assertEqual(len(self.installed("claude")), 1)
        self.assertEqual(len(self.installed("codex")), 1)
        result = self.install()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.installed("claude")), 2)
        self.assertEqual(len(self.installed("codex")), 2)

    def test_without_variables_uses_the_cli_defaults(self):
        for variable in ("CLAUDE_CONFIG_DIR", "CODEX_HOME"):
            del self.env[variable]
        self.env["HOME"] = str(self.root)
        for runtime in ("claude", "codex"):
            (self.root / runtime).rename(self.root / f".{runtime}")
        result = self.install("--plugin", "one")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.installed(".claude")), 1)
        self.assertEqual(len(self.installed(".codex")), 1)

    def test_nonzero_cli_exit_is_failure(self):
        result = self.install("--plugin", "one", fault="command")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stderr.count("終了コード 17"), 2)
        self.assertNotIn("を確認", result.stdout)

    def test_registry_and_cache_version_are_both_verified(self):
        for fault in ("listed-version", "cache-version"):
            with self.subTest(fault=fault):
                result = self.install("--plugin", "one", fault=fault)
                self.assertEqual(result.returncode, 1)
                self.assertEqual(result.stderr.count("要求した version は 1.2.3"), 2)
                self.assertNotIn("を確認", result.stdout)

    def test_stale_content_with_the_same_version_is_failure(self):
        skills = {name: self.repo / "plugins/foundations" / name / "skills/work/SKILL.md" for name in ("one", "two")}
        for skill in skills.values():
            skill.parent.mkdir(parents=True)
            skill.write_text("前の中身")
        removed = skills["two"].parent / "removed.md"
        removed.write_text("後で消す資料")
        self.assertEqual(self.install().returncode, 0)
        cache = self.root / "claude/plugins/cache/fixture"
        before = {path: path.read_bytes() for path in cache.rglob("*") if path.is_file()}

        skills["one"].write_text("新しい中身")
        removed.unlink()
        result = self.install()
        self.assertEqual(result.returncode, 1)
        self.assertIn("one@fixture 1.2.3（skills/work/SKILL.md）", result.stderr)
        self.assertIn("two@fixture 1.2.3（skills/work/removed.md）", result.stderr)
        self.assertIn("version が上がっていない", result.stderr)
        self.assertNotIn("claude: one@fixture 1.2.3 を確認", result.stdout)
        self.assertIn("codex: one@fixture 1.2.3 を確認", result.stdout)
        self.assertEqual({path: path.read_bytes() for path in cache.rglob("*") if path.is_file()}, before)

        self.write_catalogs(self.repo, version="1.2.4")
        result = self.install()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_files_made_while_using_the_plugin_are_not_stale(self):
        self.assertEqual(self.install("--plugin", "one").returncode, 0)
        for base in (self.repo / "plugins/foundations/one", self.root / "claude/plugins/cache/fixture/one/1.2.3"):
            compiled = base / f"scripts/__pycache__/{base.name}.pyc"
            compiled.parent.mkdir(parents=True)
            compiled.write_bytes(b"compiled")
        result = self.install("--plugin", "one")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_unreadable_initial_state_does_not_change_registry(self):
        result = self.install("--plugin", "one", fault="invalid-list")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stderr.count("有効な JSON ではない"), 2)
        for runtime in ("claude", "codex"):
            self.assertFalse((self.root / runtime / "fixture-state.json").exists())

    def test_remote_declaration_must_match_requested_version(self):
        remote = self.root / "remote"
        self.write_catalogs(remote, version="9.9.9")
        result = self.install("--plugin", "one", local=False, marketplace=remote)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(result.stderr.count("指定した version が無い"), 2)
        self.assertEqual(self.installed("claude"), [])
        self.assertEqual(self.installed("codex"), [])


if __name__ == "__main__":
    unittest.main()
