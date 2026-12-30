#!/usr/bin/env python3
"""SKILL.md の行数と、internal の資料ごとの参照元を並べる。合否は付けない。

使い方: list-skill-sizes.py [plugin 名 ...]
"""
import re
import sys
from pathlib import Path

GUIDE = 80  # SKILL.md の行数の目安
LINK = re.compile(r"\]\(([^)#\s]+)")


def targets(source: Path) -> set[Path]:
    """資料が指す、同じリポジトリの中のファイル。"""
    links = LINK.findall(source.read_text(encoding="utf-8"))
    return {(source.parent / link).resolve() for link in links if "://" not in link}


def report(plugin: Path, shared: set[str]) -> list[str]:
    lines = [f"## {plugin.name}", "", "| SKILL.md | 行数 | 参照元の公開 skill |", "|---|---|---|"]
    sources = [p for p in plugin.rglob("*.md") if p.relative_to(plugin).parts[0] in ("skills", "internal")]
    linked = {source: targets(source) for source in sources}
    for skill in sorted(plugin.glob("*/*/SKILL.md")):
        kind, name = skill.relative_to(plugin).parts[:2]
        if kind not in ("skills", "internal"):
            continue
        size = len(skill.read_text(encoding="utf-8").splitlines())
        users = "—"
        if kind == "internal":
            found = {s.relative_to(plugin).parts[1] for s, to in linked.items()
                     if s.relative_to(plugin).parts[0] == "skills"
                     and any(t.is_relative_to(skill.parent.resolve()) for t in to)}
            users = "、".join(sorted(found)) or "直接は無い"
            if name in shared:
                users += "（元は plugins/shared-knowledge）"
        lines.append(f"| {kind}/{name} | {size}{' **目安超え**' if size > GUIDE else ''} | {users} |")
    return lines + [""]


def main() -> int:
    root = Path(__file__).resolve().parents[3]
    plugins = {p.name: p for group in ("product-development", "foundations")
               for p in sorted((root / "plugins" / group).iterdir()) if p.is_dir()}
    names = sys.argv[1:] or list(plugins)
    if unknown := [n for n in names if n not in plugins]:
        print(f"plugin が無い: {', '.join(unknown)}", file=sys.stderr)
        return 1
    shared = {p.parent.name for p in (root / "plugins/shared-knowledge").glob("*/SKILL.md")}
    for name in names:
        print("\n".join(report(plugins[name], shared)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
