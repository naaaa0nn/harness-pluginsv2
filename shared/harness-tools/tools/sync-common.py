#!/usr/bin/env python3
"""shared/common/<名前>/ を、宣言した配布物の internal/<名前>/ へ複製する。

配布物は自己完結していなければならないが、同じ判断を複数の流れが使うことがある。
持ち主を shared/common/ に一つ置き、ここから各配布物へ複製して commit する。
複製側を直しても、検査が持ち主との不一致で落ちる。
"""
from __future__ import annotations

import filecmp
import json
import shutil
import sys
from pathlib import Path

RUNTIMES = ("claude", "codex")


def declarations(repository: Path) -> list[tuple[Path, str]]:
    """(配布物, 共有する内部 skill の名前) の一覧を manifest から読む。"""
    found: list[tuple[Path, str]] = []
    for manifest in sorted(repository.glob("plugins/*/*/.claude-plugin/plugin.json")):
        package = manifest.parent.parent
        harness = json.loads(manifest.read_text(encoding="utf-8")).get("metadata", {}).get("harness", {})
        for name in harness.get("sharedInternal", []):
            found.append((package, name))
    return found


def differs(source: Path, target: Path) -> bool:
    if not target.exists():
        return True
    comparison = filecmp.dircmp(source, target)
    if comparison.left_only or comparison.right_only or comparison.diff_files or comparison.funny_files:
        return True
    return any(differs(source / name, target / name) for name in comparison.common_dirs)


def main(argv: list[str]) -> int:
    repository = Path(argv[1] if len(argv) > 1 else ".").resolve()
    check = "--check" in argv
    problems: list[str] = []
    changed: list[str] = []
    for package, name in declarations(repository):
        source = repository / "shared" / "common" / name
        target = package / "internal" / name
        if not source.is_dir():
            problems.append(f"持ち主が無い: {source}")
            continue
        if not differs(source, target):
            continue
        if check:
            problems.append(f"複製が持ち主と一致しない: {target}")
            continue
        if target.exists():
            shutil.rmtree(target)
        shutil.copytree(source, target)
        changed.append(str(target.relative_to(repository)))
    for problem in problems:
        print(f"FAIL: {problem}", file=sys.stderr)
    for path in changed:
        print(f"複製した: {path}")
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
