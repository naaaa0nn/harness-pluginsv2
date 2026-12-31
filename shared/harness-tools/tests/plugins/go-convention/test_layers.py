#!/usr/bin/env python3
"""layers が、置き場の見本の違反だけを指摘することを確かめる。"""
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

TESTS = Path(__file__).resolve().parent
SOURCE = TESTS.parents[4] / "plugins/product-development/go-convention/skills/implement-in-go/assets/examples/tools/layers"
MARK = "// 指摘: "


class Layers(unittest.TestCase):
    def test_layers(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            module = Path(temporary).resolve() / "library"
            shutil.copytree(TESTS / "layers", module)
            shutil.copytree(SOURCE, module / "tools/layers")
            result = subprocess.run(["go", "run", "./tools/layers", "./..."], cwd=module, capture_output=True, text=True)
            output = result.stdout + result.stderr
            found: dict[tuple[str, int], str] = {}
            for path, line, message in re.findall(r"^(\S+\.go):(\d+):\d+: (.*)$", output, re.M):
                place = (Path(path).relative_to(module).as_posix(), int(line))
                found[place] = f"{found.get(place, '')} {message}"
            want = {
                (path.relative_to(module).as_posix(), number): line.split(MARK, 1)[1].strip()
                for path in module.rglob("*.go")
                if "tools" not in path.relative_to(module).parts
                for number, line in enumerate(path.read_text().splitlines(), 1)
                if MARK in line
            }
            self.assertTrue(want)
            self.assertEqual(sorted(found), sorted(want), output)
            for place, text in want.items():
                self.assertIn(text, found[place])


if __name__ == "__main__":
    unittest.main()
