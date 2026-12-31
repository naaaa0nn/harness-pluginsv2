#!/usr/bin/env python3
"""tooling.md の golangci-lint の設定が、見本の違反だけを指摘し、同梱の検査のソースを通すことを確かめる。"""
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

TESTS = Path(__file__).resolve().parent
SKILL = TESTS.parents[4] / "plugins/product-development/go-convention/skills/implement-in-go"
MARK = re.compile(r"// lint(-next)?: (.*)")  # -next は次の行への指摘。//nolint の行には、理由と読まれるので印を書けない


def lint(module: Path) -> dict[tuple[str, int], str]:
    """設定を置いて走らせ、場所ごとの指摘を返す。"""
    config = re.search(r"```yaml\n(.*?)```", (SKILL / "references/code/tooling.md").read_text(), re.S)
    assert config is not None
    (module / ".golangci.yml").write_text(config.group(1))
    result = subprocess.run(
        ["golangci-lint", "run", "--allow-parallel-runners", "--max-same-issues=0", "--max-issues-per-linter=0",
         "--output.text.print-issued-lines=false", "./..."],
        cwd=module, capture_output=True, text=True,
    )
    if result.returncode not in (0, 1):
        raise AssertionError(result.stdout + result.stderr)
    found: dict[tuple[str, int], str] = {}
    for path, line, message in re.findall(r"^(\S+\.go):(\d+)(?::\d+)?: (.*)$", result.stdout, re.M):
        found[path, int(line)] = f"{found.get((path, int(line)), '')} {message}"
    return found


class LintConfig(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.module = Path(temporary.name).resolve() / "library"

    def test_only_violations_are_reported(self) -> None:
        shutil.copytree(TESTS / "lint", self.module)
        want = {
            (path.relative_to(self.module).as_posix(), number + bool(mark[1])): mark[2].strip()
            for path in self.module.rglob("*.go")
            for number, line in enumerate(path.read_text().splitlines(), 1)
            if (mark := MARK.search(line))
        }
        self.assertTrue(want)
        found = lint(self.module)
        self.assertEqual(sorted(found), sorted(want), found)
        for place, text in want.items():
            self.assertIn(text, found[place])

    def test_bundled_checkers_pass(self) -> None:
        self.module.mkdir()
        for name in ("go.mod", "go.sum"):
            shutil.copy(TESTS / "closedtypes" / name, self.module)
        for name in ("closedtypes", "layers"):
            shutil.copytree(SKILL / "assets/examples/tools" / name, self.module / "tools" / name)
        self.assertEqual(lint(self.module), {})


if __name__ == "__main__":
    unittest.main()
