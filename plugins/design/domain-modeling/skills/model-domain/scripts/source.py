#!/usr/bin/env python3
"""業務知識資料から、参照先として存在する BDD 見出しを読む。"""

from __future__ import annotations

from pathlib import Path
import re
from collections.abc import Iterator

HEADING = re.compile(r"^ {0,3}(#{1,6})[ \t]+(.+?)[ \t]*$")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")
LIST_ITEM = re.compile(r"^ {0,3}(?:[-+*]|[0-9]{1,9}[.)]) {1,4}(?=\S)")
BLOCK_START = re.compile(r"^ {0,3}(?:#{1,6}(?:\s|$)|>|<!--|(?:[-*_] *){3,}$|=+ *$)")
INLINE = re.compile(r"\\[\\`<]|(`+)|<!--|-->")
TABLE_MARKER = re.compile(r"^ {0,3}<!-- domain-model:(?:elements|relations) -->[ \t]*$")
BDD_ID = re.compile(r"^\[(BDD-(?:[A-Z]+-)*[0-9]{3,})\](?:\s|$)")


def regular_file(raw: str, label: str) -> Path:
    """絶対 path で指定された通常ファイルを返す。"""
    path = Path(raw)
    if not path.is_absolute():
        raise ValueError(f"{label}が絶対pathではない: {raw}")
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"{label}が通常ファイルではない: {raw}")
    return path.resolve()


def code_span_end(lines, row, column, delimiter, *, paragraph, base):
    """同じインライン範囲内で、同じ長さの backtick の終端を探す。"""
    closing = re.compile(r"(?<!`)" + delimiter + r"(?!`)")
    for index in range(row, len(lines)):
        line = lines[index]
        if index != row:
            content = line.expandtabs(4)[base:]
            if not paragraph or not content.strip() or BLOCK_START.match(content) or FENCE.match(content) or LIST_ITEM.match(content):
                break
        match = closing.search(line, column if index == row else 0)
        if match:
            return index, match.start(), match.end()
    return None


def markdown_lines(text: str, *, keep_table_markers: bool = False) -> Iterator[str]:
    """コード例と説明コメントを除いた行を返す。表の目印だけは必要に応じて残す。"""
    fence = ""
    fence_indent = 0
    in_comment = False
    in_comment_block = False
    paragraph = False
    list_indents: list[int] = []
    lines = text.splitlines()
    code_row, code_column = -1, 0
    for row, line in enumerate(lines):
        if in_comment_block:
            in_comment_block = "-->" not in line
            yield ""
            continue
        expanded = line.expandtabs(4)
        indent = len(expanded) - len(expanded.lstrip(" "))
        if fence:
            if not expanded.strip() or indent >= fence_indent:
                marker = FENCE.match(expanded[fence_indent:])
                if marker and marker[1].startswith(fence) and not marker[2].strip():
                    fence = ""
                yield ""
                continue
            fence = ""
        if not in_comment:
            if not expanded.strip():
                paragraph = False
                yield ""
                continue
            while list_indents and list_indents[-1] > indent:
                list_indents.pop()
            base = list_indents[-1] if list_indents else 0
            content = expanded[base:]
            if indent - base >= 4 and not paragraph:
                yield ""
                continue
            item = LIST_ITEM.match(content)
            if item:
                base += item.end()
                list_indents.append(base)
                content = expanded[base:]
            marker = FENCE.match(content)
            if marker and (marker[1][0] == "~" or "`" not in marker[2]):
                fence = marker[1]
                fence_indent = base
                paragraph = False
                yield ""
                continue
            paragraph = not BLOCK_START.match(content)
            if keep_table_markers and TABLE_MARKER.fullmatch(line):
                yield line
                continue
            comment = re.match(r"^ {0,3}<!--", content)
            if comment:
                in_comment_block = "-->" not in content[comment.end():]
                yield ""
                continue

        # コメントの位置を残し、離れた断片から見出しや参照が生まれるのを防ぐ。
        started_in_comment = in_comment
        visible = list(line)
        position = len(line) if row < code_row else code_column if row == code_row else 0
        while position < len(line):
            if in_comment:
                closing = line.find("-->", position)
                end = len(line) if closing < 0 else closing + 3
                visible[position:end] = " " * (end - position)
                in_comment = closing < 0
                position = end
                continue
            token = INLINE.search(line, position)
            if not token:
                break
            position = token.end()
            if token[0] == "<!--":
                visible[token.start():position] = " " * len(token[0])
                in_comment = True
            elif token[1]:
                closing = code_span_end(lines, row, position, token[1], paragraph=paragraph, base=base)
                if closing:
                    code_row, _, code_column = closing
                    position = code_column if code_row == row else len(line)
        # 行頭がコメントの終端だけでも、後ろの文字は元の行の見出しではない。
        yield (" " if started_in_comment else "") + "".join(visible)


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
