#!/usr/bin/env python3
"""closedtypes と golangci-lint の設定が、見本の違反だけを指摘することを確かめる。"""
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

TESTS = Path(__file__).resolve().parent
ROOT = TESTS.parents[4]
SKILL = ROOT / "plugins/product-development/go-convention/skills/implement-in-go"
FINDING = re.compile(r"^(\S+\.go):(\d+):\d+: (.*)$", re.M)


def expected(module: Path, mark: str) -> dict[tuple[str, int], str]:
    return {
        (path.relative_to(module).as_posix(), number): line.split(mark, 1)[1].strip()
        for path in module.rglob("*.go")
        if path.relative_to(module).parts[0] != "tools"
        for number, line in enumerate(path.read_text().splitlines(), 1)
        if mark in line
    }


class ClosedTypes(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        temporary = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temporary.cleanup)
        cls.module = Path(temporary.name).resolve() / "library"
        shutil.copytree(TESTS / "closedtypes", cls.module)
        shutil.copytree(SKILL / "assets/examples/tools/closedtypes", cls.module / "tools/closedtypes")

    def run_tool(self, *command: str) -> dict[tuple[str, int], str]:
        result = subprocess.run(command, cwd=self.module, capture_output=True, text=True)
        output = result.stdout + result.stderr
        found = {
            ((self.module / file).resolve().relative_to(self.module).as_posix(), int(line)): message
            for file, line, message in FINDING.findall(output)
        }
        self.assertTrue(found, output)
        return found

    def assert_findings(self, found: dict, mark: str) -> None:
        want = expected(self.module, mark)
        self.assertEqual(sorted(found), sorted(want), found)
        for place, text in want.items():
            self.assertIn(text, found[place])

    def test_closedtypes(self) -> None:
        self.assert_findings(self.run_tool("go", "run", "./tools/closedtypes", "./..."), "// 指摘: ")

    def test_default_does_not_hide_missing_type(self) -> None:
        text = (SKILL / "references/code/tooling.md").read_text()
        config = re.search(r"```yaml\n(.*?)```", text, re.S)
        self.assertIsNotNone(config)
        (self.module / ".golangci.yml").write_text(config.group(1))
        verify = subprocess.run(["golangci-lint", "config", "verify"], cwd=self.module, capture_output=True, text=True)
        self.assertEqual(verify.returncode, 0, verify.stdout + verify.stderr)
        found = self.run_tool("golangci-lint", "run", "--enable-only=gochecksumtype", "./...")
        self.assert_findings(found, "// golangci-lint: ")

    def test_tool_passes_its_own_check(self) -> None:
        result = subprocess.run(["go", "run", "./tools/closedtypes", "./tools/..."], cwd=self.module, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
