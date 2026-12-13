"""Go 標準の構文解析器で、テスト関数、ケース表、行コメントを読む。"""

from __future__ import annotations

import json
import os
from pathlib import Path
import subprocess

SKIP_DIRS = {".git", "vendor"}


def test_files(root: Path) -> list[Path]:
    return sorted(
        path for path in root.rglob("*_test.go")
        if path.is_file() and SKIP_DIRS.isdisjoint(path.relative_to(root).parts)
    )


def read_test_files(paths: list[Path]) -> list[dict]:
    helper = Path(__file__).with_name("read-test-cases.go").resolve()
    env = {
        **os.environ,
        "GO111MODULE": "off",
        "GOFLAGS": "",
        "GOPROXY": "off",
        "GOTOOLCHAIN": "local",
        "GOWORK": "off",
    }
    try:
        process = subprocess.run(
            ["go", "run", str(helper)],
            input=json.dumps([str(path.resolve()) for path in paths]),
            text=True,
            capture_output=True,
            cwd=helper.parent,
            env=env,
            check=False,
        )
    except OSError as error:
        raise ValueError(f"Go の構文解析器を起動できない: {error}") from error
    if process.returncode != 0:
        raise ValueError(f"Go のテストを読めない: {process.stderr.strip()}")
    return json.loads(process.stdout)
