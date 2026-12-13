#!/usr/bin/env python3
"""業務知識資料から、参照先として存在する BDD 見出しを読む。"""

from __future__ import annotations

from pathlib import Path
import re

HEADING = re.compile(r"^(#{1,6})[ ]+(.+?)[ ]*$")
BDD_ID = re.compile(r"^\[(BDD-(?:[A-Z]+-)?[0-9]{3,})\](?:\s|$)")


def regular_file(raw: str, label: str) -> Path:
    """絶対 path で指定された通常ファイルを返す。"""
    path = Path(raw)
    if not path.is_absolute():
        raise ValueError(f"{label}が絶対pathではない: {raw}")
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"{label}が通常ファイルではない: {raw}")
    return path.resolve()


def bdd_ids(source: Path) -> set[str]:
    """コードフェンス外にある H2 と H3 の BDD 見出しの ID を返す。"""
    ids: set[str] = set()
    in_fence = False
    for line in source.read_text(encoding="utf-8").splitlines():
        if line.startswith("```"):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        match = HEADING.match(line)
        if match and len(match.group(1)) in (2, 3):
            bdd = BDD_ID.match(match.group(2))
            if bdd:
                ids.add(bdd.group(1))
    return ids
