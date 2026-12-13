#!/usr/bin/env python3
"""業務知識資料から、参照先として存在する BDD 見出しを読む。"""

from __future__ import annotations

from pathlib import Path
import re
from collections.abc import Iterator

HEADING = re.compile(r"^ {0,3}(#{1,6})[ \t]+(.+?)[ \t]*$")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
TABLE_MARKER = re.compile(r"^ {0,3}<!-- domain-model:(?:elements|relations) -->[ \t]*$")
BDD_ID = re.compile(r"^\[(BDD-(?:[A-Z]+-)?[0-9]{3,})\](?:\s|$)")


def regular_file(raw: str, label: str) -> Path:
    """絶対 path で指定された通常ファイルを返す。"""
    path = Path(raw)
    if not path.is_absolute():
        raise ValueError(f"{label}が絶対pathではない: {raw}")
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"{label}が通常ファイルではない: {raw}")
    return path.resolve()


def markdown_lines(text: str, *, keep_table_markers: bool = False) -> Iterator[str]:
    """コード例と説明コメントを除いた行を返す。表の目印だけは必要に応じて残す。"""
    fence = ""
    in_comment = False
    for line in text.splitlines():
        marker = FENCE.match(line)
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip():
                fence = ""
            yield ""
            continue
        if not in_comment:
            if marker and (marker[1][0] == "~" or "`" not in marker[2]):
                fence = marker[1]
                yield ""
                continue
            if keep_table_markers and TABLE_MARKER.fullmatch(line):
                yield line
                continue
        visible = []
        while line:
            before, delimiter, line = line.partition("-->" if in_comment else "<!--")
            if not in_comment:
                visible.append(before)
            if delimiter:
                in_comment = not in_comment
        yield "".join(visible)


def bdd_ids(source: Path) -> set[str]:
    """本文にある H2 と H3 の BDD 見出しの ID を返す。"""
    ids: set[str] = set()
    for line in markdown_lines(source.read_text(encoding="utf-8")):
        match = HEADING.match(line)
        if match and len(match.group(1)) in (2, 3):
            bdd = BDD_ID.match(match.group(2))
            if bdd:
                ids.add(bdd.group(1))
    return ids
